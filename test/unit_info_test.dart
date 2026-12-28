import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/code/code_view.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_page.dart';
import 'package:pepeunit_client/features/units/unit_facts.dart';
import 'package:pepeunit_client/features/units/unit_forms.dart';
import 'package:pepeunit_client/features/units/unit_page.dart';
import 'package:pepeunit_client/features/units/unit_panels.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/main.dart';

void main() {
  for (final auto in [true, false]) {
    testWidgets('the overview includes the selected version with auto=$auto', (
      tester,
    ) async {
      final requests = await openInfo(tester, auto: auto);

      expect(requests, ['/api/v1/units/u1']);
      expect(find.text('Состояние аппарата'), findsOneWidget);
      expect(find.text('Информация'), findsNothing);
      expect(find.text(auto ? 'Выбрано v2' : 'Выбрано v1'), findsOneWidget);
      expect(find.text('Устройство v0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an unresolved tag preserves the other unit information', (
    tester,
  ) async {
    await openInfo(tester, unresolvedTag: true);

    expect(find.text('Устройство v0'), findsOneWidget);
    expect(find.text('80 МГц'), findsOneWidget);
    expect(find.text('Ядра 2'), findsOneWidget);
    expect(find.text('2026.01.15 12:00:00 UTC'), findsOneWidget);
    expect(find.text('с запуска'), findsOneWidget);
    expect(find.text('Занято 16 КБ (40%)'), findsOneWidget);
    expect(find.text('Шлюз 192.0.2.1'), findsOneWidget);
    expect(find.text('Выбрано —'), findsNothing);
    expect(find.text('Ветка'), findsOneWidget);
    expect(find.text('main'), findsOneWidget);
    expect(find.text('—'), findsNothing);
    expect(find.text('Ошибка'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unit status cards share a height without hiding telemetry', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _loadAppFont();
    await openInfo(tester);

    Finder card(String title) => find.byWidget(
      tester
          .element(
            find.descendant(
              of: find.byType(UnitFacts),
              matching: find.text(title),
            ),
          )
          .findAncestorWidgetOfExactType<WorkspaceSurface>()!,
    );
    for (final width in [320.0, 390.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
      final heights = [
        for (final title in [
          'Сеть',
          'ОЗУ',
          'Флеш-память',
          'Время',
          'Процессор',
        ])
          tester.getSize(card(title)).height,
      ];
      for (final height in heights) {
        expect(height, closeTo(heights.first, .1), reason: 'At width $width');
      }
      expect(find.text('Свободно 1 КБ'), findsOneWidget);
      expect(find.text('2026.01.15 12:00:00 UTC'), findsOneWidget);
      expect(find.text('Ядра 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('viewing another unit does not call the restricted endpoint', (
    tester,
  ) async {
    final requests = await openInfo(
      tester,
      owned: false,
      auto: false,
      route: '/units/u1/commands',
    );

    expect(requests, ['/api/v1/units/u1']);
    expect(find.text('Состояние аппарата'), findsOneWidget);
    expect(find.text('Управление аппаратом'), findsNothing);
    expect(find.text('Логи'), findsNothing);
    expect(find.text('Команды аппарата'), findsNothing);
    expect(_action('update-firmware'), findsNothing);
    expect(_action('create-dashboard'), findsNothing);
    expect(find.text('Выбрано v1'), findsOneWidget);
    expect(find.text('Устройство v0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the unit creator can generate a dashboard when DataPipe is on', (
    tester,
  ) async {
    final requests = await openInfo(tester, dataPipeEnabled: false);
    final unit = tester.element(find.byType(UnitPage));
    final router = GoRouter.of(unit);
    final model = AppScope.of(unit);
    final action = _action('create-dashboard');
    expect(action, findsNothing);
    expect(find.text('Состояние аппарата'), findsOneWidget);

    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      datapipe: true,
    );
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(
      requests.where((path) => path == '/api/v1/units/u1/dashboard'),
      hasLength(1),
    );
    expect(router.state.uri.path, '/dashboards/generated');
    expect(
      tester.widget<DashboardPage>(find.byType(DashboardPage)).uuid,
      'generated',
    );
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(UnitPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the creator can request a firmware update from the header', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _loadAppFont();
    final requests = await openInfo(tester, dataPipeEnabled: true);
    final update = _action('update-firmware');
    final refresh = _action('card');
    final dashboard = _action('create-dashboard');
    expect(tester.widget<CatalogButton>(update).primary, isTrue);
    expect(tester.getCenter(dashboard).dy, tester.getCenter(refresh).dy);
    expect(tester.getCenter(update).dy, tester.getCenter(refresh).dy);
    expect(
      tester.getCenter(dashboard).dx,
      lessThan(tester.getCenter(refresh).dx),
    );
    expect(
      tester.getCenter(update).dx,
      greaterThan(tester.getCenter(refresh).dx),
    );
    await tester.tap(update);
    await tester.pumpAndSettle();

    expect(requests, [
      '/api/v1/units/u1',
      '/api/v1/units/u1/firmware/update',
      '/api/v1/units/u1',
    ]);
    expect(find.text('Готово'), findsOneWidget);
  });

  testWidgets('a long unit title leaves room for the firmware update label', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _loadAppFont();
    const title = 'Контрольная панель климатической системы в мастерской';
    await openInfo(tester, dataPipeEnabled: true, name: title);
    final dashboard = _action('create-dashboard');
    final refresh = _action('card');
    final update = _action('update-firmware');

    for (final width in [800.0, 960.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);

      for (final (button, text) in [
        (dashboard, 'Создать панель'),
        (refresh, 'Обновить'),
        (update, 'Обновить до последнего тега'),
      ]) {
        final label = find.descendant(
          of: button,
          matching: find.byWidgetPredicate(
            (widget) => widget is RichText && widget.text.toPlainText() == text,
          ),
        );
        expect(label, findsOneWidget, reason: '$text at width $width');
        expect(
          tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
          isFalse,
          reason: '$text at width $width',
        );
      }

      final dashboardCenter = tester.getCenter(dashboard);
      final refreshCenter = tester.getCenter(refresh);
      final updateCenter = tester.getCenter(update);
      expect(dashboardCenter.dy, refreshCenter.dy);
      expect(refreshCenter.dy, updateCenter.dy);
      expect(dashboardCenter.dx, lessThan(refreshCenter.dx));
      expect(refreshCenter.dx, lessThan(updateCenter.dx));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the creator can send all five standard commands', (
    tester,
  ) async {
    final sent = <String, String>{};
    final requests = await openInfo(
      tester,
      withDocumentation: true,
      route: '/units/u1/commands',
      commandMessages: sent,
      latestUpdate: false,
      pendingUpdate: true,
    );

    expect(find.text('Команды аппарата'), findsOneWidget);
    expect(
      tester.widget<CatalogButton>(_action('update-firmware')).onPressed,
      isNull,
    );
    for (final action in [
      'command-update',
      'command-reset',
      'command-log-sync',
      'command-env-update',
      'command-io-topics-update',
    ]) {
      final button = _action(action);
      expect(tester.widget<CatalogButton>(button).onPressed, isNotNull);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Команда отправлена'), findsOneWidget);
    }
    expect(requests, contains('/api/v1/units/u1/firmware/update'));
    expect(sent, {
      'reset': '{"command":"Reset"}',
      'log_sync': '{"command":"LogSync"}',
      'env_update': '{"command":"EnvUpdate"}',
      'io_topics_update': '{"command":"IOTopicsUpdate"}',
    });
  });

  testWidgets(
    'a missing command input never sends to a similarly named topic',
    (tester) async {
      final sent = <String, String>{};
      await openInfo(
        tester,
        route: '/units/u1/commands',
        commandMessages: sent,
        missingCommand: 'reset',
      );

      expect(
        tester.widget<CatalogButton>(_action('command-update')).onPressed,
        isNull,
      );
      await tester.tap(_action('command-reset'));
      await tester.pumpAndSettle();
      expect(
        find.text('В выбранной версии аппарата нет входа reset.'),
        findsOneWidget,
      );
      expect(sent, isEmpty);
    },
  );

  testWidgets('work sections preserve the unit portrait and open on demand', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final files = MemoryKeyFilePort();
    final requests = await openInfo(
      tester,
      withDocumentation: true,
      files: files,
    );
    final avatar = find.byType(UnitAvatar);
    final portrait = tester.element(avatar);
    Finder sectionButton(String label) =>
        find.widgetWithText(TextButton, label);
    final installationLink = sectionButton('Установка');
    final environmentLink = sectionButton('Переменные окружения');
    final ioLink = sectionButton('Входы и выходы');
    final connect = sectionButton('Связать топики');
    expect(connect, findsOneWidget);
    expect(tester.getRect(connect).left, tester.getRect(ioLink).left);
    expect(
      tester.getCenter(installationLink).dy,
      lessThan(tester.getCenter(environmentLink).dy),
    );
    expect(
      tester.getCenter(environmentLink).dy,
      lessThan(tester.getCenter(ioLink).dy),
    );
    expect(find.text('Алгоритм работы'), findsOneWidget);
    expect(
      find.textContaining(
        'Relay command controls the output.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    Future<void> section(String label) async {
      await tester.tap(sectionButton(label));
      await tester.pumpAndSettle();
      expect(tester.element(avatar), same(portrait));
      expect(find.text('Состояние аппарата'), findsNothing);
    }

    await section('Логи');
    expect(tester.getSize(find.byType(UnitLogPanel)).height, lessThan(90));
    expect(
      find.textContaining('Test log message', findRichText: true),
      findsOne,
    );
    await section('Хранилище');
    expect(find.text('Хранилище аппарата'), findsOneWidget);
    expect(tester.getSize(find.byType(UnitStoragePanel)).height, lessThan(90));
    await section('Переменные окружения');
    expect(find.text('Максимум 256 симв. в окружении'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byType(UnitEnvPanel),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      'MODE=test\n',
    );
    expect(find.text('unit.yml · env'), findsNothing);
    await section('Установка');
    expect(find.text('wifi-relay-esp32s3.bin'), findsOneWidget);
    expect(find.text('.env'), findsOneWidget);
    expect(find.text('io_topics.yml'), findsOneWidget);
    expect(find.text('Инструкция по установке'), findsOneWidget);
    expect(
      find.textContaining('Connect the board', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Serial port', findRichText: true),
      findsOneWidget,
    );
    final assetCard = find.byKey(const ValueKey('installation-file-asset'));
    final asset = tester.getTopLeft(assetCard);
    final envCard = find.byKey(const ValueKey('installation-file-env'));
    final env = tester.getTopLeft(envCard);
    final topics = tester.getTopLeft(
      find.byKey(const ValueKey('installation-file-topics')),
    );
    expect(asset.dy, env.dy);
    expect(env.dy, topics.dy);
    expect(asset.dx, lessThan(env.dx));
    expect(env.dx, lessThan(topics.dx));
    await tester.tap(
      find.descendant(of: envCard, matching: find.text('Скачать')),
    );
    await tester.pumpAndSettle();
    expect(files.savedName, '.env');
    expect(utf8.decode(files.saved!), 'MODE=test\n');
    expect(tester.widget<WorkspaceSurface>(assetCard).color, isNull);
    final downloadAsset = _action('files-asset');
    await tester.tap(downloadAsset);
    await tester.pumpAndSettle();
    expect(files.savedName, 'wifi-relay-esp32s3.bin');
    expect(files.saved, [0xe9, 0x01, 0x02]);
    expect(tester.widget<WorkspaceSurface>(assetCard).color, isNull);
    expect(tester.widget<CatalogButton>(downloadAsset).busy, isFalse);
    await section('Входы и выходы');
    expect(requests, [
      '/api/v1/units/u1',
      '/api/v1/units/u1/firmware/documentation',
      '/api/v1/unit-logs',
      '/api/v1/units/u1/storage',
      '/api/v1/units/u1/env',
      '/api/v1/units/u1/env/max-size',
      '/api/v1/units/u1/env',
      '/api/v1/units/u1/firmware/asset',
      '/api/v1/unit-io',
    ]);

    final router = GoRouter.of(tester.element(find.byType(UnitPage)));
    router.go('/units/u1/work/files');
    await tester.pumpAndSettle();
    expect(find.text('io_topics.yml'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long logs and storage scroll inside their own panels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(520, 510);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = await openInfo(
      tester,
      route: '/units/u1?view=logs',
      logs: List.generate(45, (i) => '$i ${'long message ' * 10}'),
      logPageSize: 30,
      storage: jsonEncode({for (var i = 0; i < 80; i++) 'entry $i': i}),
    );
    final page = find.byType(UnitPage);
    final logs = find.byType(UnitLogPanel);
    final storage = find.byType(UnitStoragePanel);
    ScrollPosition panelPosition(Finder viewer) => tester
        .state<ScrollableState>(
          find.descendant(of: viewer, matching: find.byType(Scrollable)),
        )
        .position;
    void expectBounded(Finder panel) {
      expect(tester.getRect(panel).bottom, lessThanOrEqualTo(510));
      expect(
        find.ancestor(of: panel, matching: find.byType(Scrollable)),
        findsNothing,
      );
    }

    expectBounded(logs);
    final logPosition = panelPosition(find.byType(LogView));
    expect(logPosition.maxScrollExtent, greaterThan(0));
    logPosition.jumpTo(logPosition.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(requests.where((path) => path == '/api/v1/unit-logs'), hasLength(2));

    GoRouter.of(tester.element(page)).go('/units/u1?view=storage');
    await tester.pumpAndSettle();
    expectBounded(storage);
    final storagePosition = panelPosition(find.byType(CodeView));
    expect(storagePosition.maxScrollExtent, greaterThan(0));
    storagePosition.jumpTo(storagePosition.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('entry 79', findRichText: true).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('installation opens for a narrow screen from a direct link', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 780);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await openInfo(
      tester,
      withDocumentation: true,
      route: '/units/u1/installation',
      dataPipeEnabled: true,
    );

    expect(find.text('wifi-relay-esp32s3.bin'), findsOneWidget);
    expect(find.text('io_topics.yml'), findsOneWidget);
    expect(find.text('Инструкция по установке'), findsOneWidget);
    final update = _action('update-firmware');
    final refresh = _action('card');
    final dashboard = _action('create-dashboard');
    expect(tester.widget<CatalogButton>(update).iconOnly, isTrue);
    expect(tester.widget<CatalogButton>(dashboard).iconOnly, isTrue);
    expect(tester.getCenter(update).dy, tester.getCenter(refresh).dy);
    expect(tester.getCenter(dashboard).dy, tester.getCenter(refresh).dy);
    expect(
      tester.getCenter(dashboard).dx,
      lessThan(tester.getCenter(refresh).dx),
    );
    expect(tester.getCenter(refresh).dx, lessThan(tester.getCenter(update).dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an environment save failure is shown in Russian', (
    tester,
  ) async {
    await openInfo(
      tester,
      withDocumentation: true,
      route: '/units/u1/installation',
      files: MemoryKeyFilePort()..failSave = true,
    );
    final download = find.descendant(
      of: find.byKey(const ValueKey('installation-file-env')),
      matching: find.text('Скачать'),
    );
    await tester.ensureVisible(download);
    await tester.tap(download);
    await tester.pumpAndSettle();

    expect(find.text('Не удалось выполнить действие.'), findsOneWidget);
    expect(find.textContaining('save failed'), findsNothing);
  });

  testWidgets('the browser download tells the user how to name .env', (
    tester,
  ) async {
    final files = _BrowserFiles();
    await openInfo(
      tester,
      withDocumentation: true,
      route: '/units/u1/installation',
      files: files,
    );
    final download = find.descendant(
      of: find.byKey(const ValueKey('installation-file-env')),
      matching: find.text('Скачать'),
    );
    await tester.ensureVisible(download);
    await tester.tap(download);
    await tester.pumpAndSettle();

    expect(files.savedName, 'pepeunit.env');
    expect(
      find.text('Переименуйте скачанный pepeunit.env в .env перед установкой.'),
      findsOneWidget,
    );
  });
}

Finder _action(String hint) => find.byWidgetPredicate(
  (widget) => widget is CatalogButton && widget.hint == hint,
);

Future<void> _loadAppFont() {
  final font = FontLoader('OpenGost Type B')
    ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
  return font.load();
}

class _BrowserFiles extends MemoryKeyFilePort {
  @override
  Future<String?> saveEnvironment({
    required Future<Uint8List> Function() loadBytes,
    String? dialogTitle,
  }) async {
    const name = 'pepeunit.env';
    await save(fileName: name, bytes: await loadBytes());
    return name;
  }
}

Future<List<String>> openInfo(
  WidgetTester tester, {
  bool auto = true,
  bool owned = true,
  bool unresolvedTag = false,
  bool withDocumentation = false,
  String route = '/units/u1',
  KeyFilePort? files,
  Map<String, String>? commandMessages,
  String? missingCommand,
  bool latestUpdate = true,
  bool pendingUpdate = false,
  bool? dataPipeEnabled,
  String name = '',
  List<String> logs = const ['Test log message'],
  int? logPageSize,
  String storage = '{}',
}) async {
  final requests = <String>[];
  var firmwareRequested = false;
  final client = MockClient((request) async {
    if (request.url.path == instancePath) {
      return http.Response('{}', 200);
    }
    requests.add(request.url.path);
    if (request.url.path == '/api/v1/units/u1/firmware/asset') {
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer t');
      expect(request.url.queryParameters, {
        'repository_tag_uuid': 'selected-tag',
        'asset_name': 'wifi-relay-esp32s3.bin',
      });
      return http.Response.bytes([0xe9, 0x01, 0x02], 200);
    }
    expect(request.headers['x-auth-token'], 't');
    if (request.url.path == '/api/v1/units/u1/dashboard') {
      expect(request.method, 'POST');
      expect(request.body, isEmpty);
      return http.Response('{"uuid":"generated","name":"Unit dashboard"}', 201);
    }
    if (request.url.path == '/api/v1/units/u1/firmware/update') {
      expect(request.method, 'POST');
      expect(request.url.queryParameters, {if (latestUpdate) 'latest': 'true'});
      firmwareRequested = true;
      return http.Response('', 204);
    }
    if (request.url.pathSegments.last == 'messages') {
      expect(request.method, 'POST');
      final input = request.url.pathSegments[3];
      expect(input, startsWith('input-'));
      final data = jsonDecode(request.body) as Map<String, Object?>;
      commandMessages![input.substring('input-'.length)] =
          data['state']! as String;
      return http.Response('', 204);
    }
    expect(request.method, 'GET');
    switch (request.url.path) {
      case '/api/v1/dashboards/generated':
        return http.Response(
          '{"uuid":"generated","name":"Unit dashboard","refresh_seconds":0}',
          200,
        );
      case '/api/v1/units/u1':
        return http.Response(
          jsonEncode({
            'uuid': 'u1',
            if (name.isNotEmpty) 'name': name,
            'creator_uuid': owned ? 'me' : 'someone-else',
            'visibility_level': 'Public',
            'is_auto_update_unit': auto,
            'selected_tag_name': unresolvedTag
                ? null
                : auto
                ? 'v2'
                : 'v1',
            'target_branch': 'main',
            if (withDocumentation) ...{
              'selected_repository_tag_uuid': 'selected-tag',
              'selected_asset_available': true,
              'target_firmware_asset': 'wifi-relay-esp32s3.bin',
            },
            'current_tag_name': 'v0',
            if (firmwareRequested)
              'firmware_update_status': 'Success'
            else if (pendingUpdate)
              'firmware_update_status': 'RequestSent',
            'unit_state': {
              'pu_tag_version': 'v0',
              'time': {'uptime': 15000, 'current_datetime': 1768478400000},
              'memory': {
                'ram_free': 24576,
                'ram_size': 40960,
                'flash_free': 1024,
                'flash_size': 4096,
              },
              'network': {'gateway': '192.0.2.1'},
              'cpu': {'frequency': 80000000, 'cores': 2},
            },
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      case '/api/v1/units/u1/firmware/documentation':
        return http.Response(
          jsonEncode({
            'repository_tag_uuid': 'selected-tag',
            'revision': 'revision',
            'installation':
                '1. **Connect the board.**\n\n'
                '   ```sh\n   esptool --port PORT\n   ```\n\n'
                '| Setting | Value |\n| --- | --- |\n'
                '| Serial port | USB |',
            'algorithm': 'Relay command controls the output.',
          }),
          200,
        );
      case '/api/v1/unit-io':
        if (request.url.queryParameters['search_string'] case final topic?) {
          expect(request.url.queryParameters['unit_uuid'], 'u1');
          expect(request.url.queryParameters['type'], 'Input');
          final rows = [
            {
              'uuid': 'custom-input',
              'unit_uuid': 'u1',
              'topic_name': 'custom_$topic',
              'type': 'Input',
            },
            if (topic != missingCommand)
              {
                'uuid': 'input-$topic',
                'unit_uuid': 'u1',
                'topic_name': topic,
                'type': 'Input',
              },
          ];
          return http.Response(
            jsonEncode({'count': rows.length, 'unit_ios': rows}),
            200,
          );
        }
        return http.Response('{"count":0,"unit_ios":[]}', 200);
      case '/api/v1/unit-logs':
        final offset = int.parse(request.url.queryParameters['offset']!);
        final limit = int.parse(request.url.queryParameters['limit']!);
        final page = logs.skip(offset).take(limit).indexed;
        return http.Response(
          jsonEncode({
            'count': logs.length,
            'unit_logs': [
              for (final (index, message) in page)
                {
                  'uuid': 'l${offset + index}',
                  'level': 'info',
                  'text': message,
                  'create_datetime': '2026-01-15T12:00:00Z',
                },
            ],
          }),
          200,
        );
      case '/api/v1/units/u1/storage':
        return http.Response(jsonEncode(storage), 200);
      case '/api/v1/units/u1/env':
        if (request.headers['accept'] == 'text/plain') {
          return http.Response('MODE=test\n', 200);
        }
        expect(request.headers['accept'], 'text/x-dotenv');
        return http.Response('MODE=test\n', 200);
      case '/api/v1/units/u1/env/max-size':
        return http.Response('{"max_chars":256}', 200);
      default:
        throw StateError('Unexpected request: ${request.url}');
    }
  });
  final api = PepeunitApi('https://devunit.pepeunit.com', client: client);
  final model = AppModel(
    store: MemoryVaultStore(),
    api: (_) => api,
    files: files,
  );
  addTearDown(model.dispose);
  addTearDown(client.close);
  await model.load();
  if (dataPipeEnabled != null || logPageSize != null) {
    model.portraits[devInstanceUrl] = InstancePortrait(
      url: devInstanceUrl,
      datapipe: dataPipeEnabled,
      pagination: logPageSize ?? 100,
    );
  }
  model.vault.instances.add(
    InstanceRecord(
      url: devInstanceUrl,
      token: 't',
      role: 'User',
      userUuid: 'me',
      active: true,
    ),
  );
  final platform = tester.binding.platformDispatcher;
  platform.defaultRouteNameTestValue = route;
  addTearDown(platform.clearDefaultRouteNameTestValue);
  await tester.pumpWidget(
    AppScope(model: model, child: const PepeunitApp(background: false)),
  );
  await tester.pumpAndSettle();
  return requests;
}
