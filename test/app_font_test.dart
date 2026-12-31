import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/library/about_page.dart';
import 'package:pepeunit_client/locale/fonts.dart';
import 'package:pepeunit_client/main.dart';

Future<int> _capitalHeight(
  String family,
  TextScaler scaler,
  double size,
) async {
  const side = 160;
  final recorder = ui.PictureRecorder();
  final painter = TextPainter(
    text: TextSpan(
      text: 'Н',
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

void main() {
  testWidgets('every bundled font updates the open screen without navigating', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
      for (final (size, target) in [(17.0, 10), (100.0, 59)]) {
        final height = await tester.runAsync(
          () => _capitalHeight(family, label.textScaler, size),
        );
        expect(height, closeTo(target, 1), reason: '$family at $size');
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
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: ClientFont(family: family, child: const SizedBox.shrink()),
        ),
      );
      final context = tester.element(find.byType(SizedBox));
      final size = MediaQuery.textScalerOf(context).scale(17);
      expect(size * fontCapHeight(family), closeTo(15, 0.001));
      expect(layoutTextScalerOf(context).scale(320), 480);
    }
  });
}
