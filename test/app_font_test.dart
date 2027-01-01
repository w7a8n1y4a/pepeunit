import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/library/about_page.dart';
import 'package:pepeunit_client/locale/fonts.dart';
import 'package:pepeunit_client/main.dart';

Future<int> _glyphHeight(
  String glyph,
  String family,
  TextScaler scaler,
  double size,
) async {
  const side = 160;
  final recorder = ui.PictureRecorder();
  final painter = TextPainter(
    text: TextSpan(
      text: glyph,
      style: TextStyle(fontFamily: family, fontSize: size, color: Colors.white),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();
  painter.paint(Canvas(recorder), Offset.zero);
  painter.dispose();
  final picture = recorder.endRecording();
  final image = await picture.toImage(side, side);
  final pixels = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  picture.dispose();
  var height = 0;
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      if (pixels[(y * side + x) * 4 + 3] >= 128) {
        height++;
        break;
      }
    }
  }
  return height;
}

Future<AppModel> _openClient(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final model = AppModel(
    store: MemoryVaultStore(),
    hostedUrl: () async => null,
  );
  addTearDown(model.dispose);
  await model.load();
  await tester.pumpWidget(
    AppScope(model: model, child: const PepeunitApp(background: false)),
  );
  await tester.pumpAndSettle();
  return model;
}

void main() {
  setUpAll(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in appFonts.values) {
      final entry = manifest.singleWhere((item) => item['family'] == family);
      final loader = FontLoader(family);
      for (final face in entry['fonts'] as List) {
        loader.addFont(rootBundle.load(face['asset'] as String));
      }
      await loader.load();
    }
  });

  testWidgets('every bundled font updates the open screen without navigating', (
    tester,
  ) async {
    final model = await _openClient(tester);
    final about = find.widgetWithText(TextButton, 'О приложении');
    final router = GoRouter.of(tester.element(find.bySemanticsLabel('Вход')));
    expect(
      Theme.of(tester.element(about)).textTheme.bodyMedium?.fontFamily,
      'OpenGost Type B',
    );
    await tester.tap(about);
    await tester.pumpAndSettle();
    for (final code in [...appFonts.keys.skip(1), defaultFont]) {
      await model.setFont(code);
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AboutPage));
      final theme = Theme.of(context);
      final family = appFonts[code]!;
      expect(GoRouter.of(context), same(router));
      expect(router.state.uri.path, '/library/about');
      expect(theme.textTheme.bodyMedium?.fontFamily, family);
      expect(theme.tooltipTheme.textStyle?.fontFamily, family);
      final label = tester.widget<RichText>(
        find.descendant(
          of: about,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is RichText &&
                widget.text.toPlainText() == 'О приложении',
          ),
        ),
      );
      expect(label.text.style?.fontFamily, family);
      final navSize = label.text.style!.fontSize!;
      expect(navSize, 18);
      for (final (glyph, size, target) in [
        ('н', 17.0, 8),
        ('x', 100.0, 47),
        ('Н', navSize, 12),
      ]) {
        final height = await tester.runAsync(
          () => _glyphHeight(glyph, family, label.textScaler, size),
        );
        expect(height, closeTo(target, 1), reason: '$family $glyph at $size');
      }
      expect(uiFontOf(context), family);
      expect(
        codeFontOf(context),
        code == defaultFont ? 'JetBrains Mono' : family,
      );
      expect(tester.takeException(), isNull, reason: code);
    }
  });

  testWidgets('font switching preserves system text zoom', (tester) async {
    for (final family in appFonts.values) {
      Future<double> sizeAt(double zoom) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(zoom)),
            child: ClientFont(family: family, child: const SizedBox.shrink()),
          ),
        );
        final context = tester.element(find.byType(SizedBox));
        expect(layoutTextScalerOf(context).scale(320), 320 * zoom);
        return MediaQuery.textScalerOf(context).scale(17);
      }

      final normal = await sizeAt(1);
      expect(await sizeAt(1.5), closeTo(normal * 1.5, 0.001));
    }
  });

  testWidgets('compact sidebar and phone drawer keep full navigation labels', (
    tester,
  ) async {
    final model = await _openClient(tester);
    final platform = tester.platformDispatcher;
    addTearDown(platform.clearTextScaleFactorTestValue);
    for (final font in [defaultFont, 'roboto']) {
      await model.setFont(font);
      for (final language in ['ru', 'en']) {
        await model.setLanguage(language);
        for (final (width, zoom, drawer) in [
          (820.0, 1.0, false),
          (360.0, 1.0, true),
          (820.0, 1.5, true),
        ]) {
          platform.textScaleFactorTestValue = zoom;
          tester.view.physicalSize = Size(width, 850);
          await tester.pumpAndSettle();
          final menu = find.byKey(const ValueKey('shell-navigation'));
          expect(menu, drawer ? findsOneWidget : findsNothing);
          if (drawer) {
            await tester.tap(menu);
            await tester.pumpAndSettle();
          }
          final labels = language == 'ru'
              ? [
                  'Поиск по приложению',
                  'Документация',
                  'Выбрать инстанс',
                  'Вход и регистрация',
                ]
              : [
                  'Search the app',
                  'Documentation',
                  'Choose instance',
                  'Login and registration',
                ];
          for (final label in labels) {
            final text = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(label).last,
                matching: find.byType(RichText),
              ),
            );
            expect(
              text.didExceedMaxLines,
              isFalse,
              reason: '$font $width x$zoom $label',
            );
          }
          if (drawer) {
            await tester.tap(find.byIcon(Icons.close).hitTestable());
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        }
      }
    }
  });
}
