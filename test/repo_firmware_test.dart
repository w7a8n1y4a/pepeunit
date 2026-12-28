import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/registry/repo_firmware.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_selection.dart';
import 'package:pepeunit_client/registry/repo.dart';

const _manifest = RepoManifest(
  name: 'Universal Test Unit',
  type: 'sensor',
  description: 'Универсальная прошивка для проверки входов и выходов аппарата.',
  platforms: [
    'linux-amd64',
    'linux-arm64',
    'esp8266',
    'esp32',
    'esp32s2',
    'esp32s3',
    'esp32c2',
    'esp32c3',
    'esp32c5',
    'esp32c6',
    'esp32c61',
  ],
);

Future<void> _show(
  WidgetTester tester, {
  RepoManifest? manifest = _manifest,
  bool hasManifest = true,
  String language = 'ru',
  double scale = 1,
}) async {
  final repo = RegistryRepo(
    uuid: 'r',
    iconUuid: '',
    platform: 'Gitlab',
    repositoryUrl: 'https://example.test/firmware.git',
    public: true,
    branches: const ['main'],
    hasManifest: hasManifest,
    manifest: manifest,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'OpenGost Type B',
        textTheme: const TextTheme(bodyMedium: TextStyle(fontSize: 17)),
      ),
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: WorkspaceSelection(
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RepoFirmware(repo: repo, language: language),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('firmware facts stay readable and selectable across widths', (
    tester,
  ) async {
    final font = FontLoader('OpenGost Type B')
      ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
    await font.load();
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [320.0, 360.0, 1000.0]) {
      await tester.binding.setSurfaceSize(Size(width, 800));
      await _show(tester);
      final name = tester.getRect(find.text(_manifest.name));
      final type = tester.getRect(find.text(_manifest.type));
      if (width < 400) {
        expect(type.top, greaterThan(name.bottom));
      } else {
        expect(type.left, greaterThan(name.right));
        expect(type.top, name.top);
      }
      expect(
        tester.getRect(find.text(_manifest.description)).top,
        greaterThan(type.bottom),
      );
      for (final value in [
        _manifest.name,
        _manifest.type,
        _manifest.description,
        ..._manifest.platforms,
      ]) {
        final text = find.text(value);
        expect(tester.getRect(text).right, lessThan(width));
        expect(tester.widget<Text>(text).maxLines, isNull);
        final rich = find.descendant(of: text, matching: find.byType(RichText));
        expect(tester.widget<RichText>(rich).selectionRegistrar, isNotNull);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('long metadata wraps inside its card with large text', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 640));
    final long = 'very-long-platform-name-' * 4;
    await _show(
      tester,
      scale: 1.8,
      language: 'en',
      manifest: RepoManifest(
        name: long,
        type: 'platform',
        description: '',
        platforms: [long],
      ),
    );
    expect(find.text('Platforms'), findsOneWidget);
    expect(find.text('Description'), findsNothing);
    expect(find.text(long), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing search fields and missing manifests stay distinct', (
    tester,
  ) async {
    await _show(tester, manifest: null);
    expect(find.text('Нет сведений для поиска'), findsOneWidget);
    expect(find.byType(WorkspaceStatus), findsNothing);
    await _show(tester, language: 'en', manifest: null, hasManifest: false);
    expect(find.text('Manifest not found'), findsOneWidget);
  });
}
