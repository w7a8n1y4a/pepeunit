import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/units/unit_forms.dart';
import 'package:pepeunit_client/features/units/unit_page.dart';
import 'package:pepeunit_client/features/units/unit_panels.dart';
import 'package:pepeunit_client/instances/instance.dart';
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
    expect(find.text('Ветка main'), findsOneWidget);
    expect(find.text('—'), findsNothing);
    expect(find.text('Ошибка'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('viewing another unit does not call the restricted endpoint', (
    tester,
  ) async {
    final requests = await openInfo(tester, owned: false, auto: false);

    expect(requests, ['/api/v1/units/u1']);
    expect(find.text('Состояние аппарата'), findsOneWidget);
    expect(find.text('Управление аппаратом'), findsNothing);
    expect(find.text('Логи'), findsNothing);
    expect(find.text('Обновить до последнего тега'), findsNothing);
    expect(find.text('Выбрано v1'), findsOneWidget);
    expect(find.text('Устройство v0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the creator can request a firmware update from the overview', (
    tester,
  ) async {
    final requests = await openInfo(tester);
    final update = find.text('Обновить до последнего тега');
    await tester.ensureVisible(update);
    await tester.tap(update);
    await tester.pumpAndSettle();

    expect(requests, [
      '/api/v1/units/u1',
      '/api/v1/units/u1/firmware/update',
      '/api/v1/units/u1',
    ]);
    expect(find.text('Готово'), findsOneWidget);
  });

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
    expect(find.text('Алгоритм работы'), findsOneWidget);
    expect(
      find.textContaining(
        'Relay command controls the output.',
        findRichText: true,
      ),
      findsOneWidget,
    );
    Future<void> section(String label) async {
      await tester.tap(find.widgetWithText(TextButton, label));
      await tester.pumpAndSettle();
      expect(tester.element(avatar), same(portrait));
      expect(find.text('Состояние аппарата'), findsNothing);
    }

    await section('Логи');
    expect(tester.getSize(find.byType(UnitLogPanel)).height, lessThan(260));
    expect(
      find.textContaining('Test log message', findRichText: true),
      findsOne,
    );
    await section('Хранилище');
    expect(find.text('Хранилище аппарата'), findsOneWidget);
    await section('Переменные окружения');
    expect(find.text('Максимум 256 симв. в окружении'), findsOneWidget);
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
    final asset = tester.getTopLeft(
      find.byKey(const ValueKey('installation-file-asset')),
    );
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
    await section('Входы и выходы');
    expect(requests, [
      '/api/v1/units/u1',
      '/api/v1/units/u1/firmware/documentation',
      '/api/v1/unit-logs',
      '/api/v1/units/u1/storage',
      '/api/v1/units/u1/env',
      '/api/v1/units/u1/env/max-size',
      '/api/v1/units/u1/env',
      '/api/v1/unit-io',
    ]);

    final router = GoRouter.of(tester.element(find.byType(UnitPage)));
    router.go('/units/u1/work/files');
    await tester.pumpAndSettle();
    expect(find.text('io_topics.yml'), findsOneWidget);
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
    );

    expect(find.text('wifi-relay-esp32s3.bin'), findsOneWidget);
    expect(find.text('io_topics.yml'), findsOneWidget);
    expect(find.text('Инструкция по установке'), findsOneWidget);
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

  testWidgets('the browser fallback tells the user how to name .env', (
    tester,
  ) async {
    final files = _FallbackFiles();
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

class _FallbackFiles extends MemoryKeyFilePort {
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
}) async {
  final requests = <String>[];
  var firmwareRequested = false;
  final client = MockClient((request) async {
    if (request.url.path == instancePath) {
      return http.Response('{}', 200);
    }
    requests.add(request.url.path);
    expect(request.headers['x-auth-token'], 't');
    if (request.url.path == '/api/v1/units/u1/firmware/update') {
      expect(request.method, 'POST');
      expect(request.url.queryParameters, {'latest': 'true'});
      firmwareRequested = true;
      return http.Response('', 204);
    }
    expect(request.method, 'GET');
    switch (request.url.path) {
      case '/api/v1/units/u1':
        return http.Response(
          jsonEncode({
            'uuid': 'u1',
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
            if (firmwareRequested) 'firmware_update_status': 'Success',
            'unit_state': {
              'pu_tag_version': 'v0',
              'time': {'uptime': 15000, 'current_datetime': 1768478400000},
              'memory': {'ram_free': 24576, 'ram_size': 40960},
              'network': {'gateway': '192.0.2.1'},
              'cpu': {'frequency': 80000000, 'cores': 2},
            },
          }),
          200,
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
        return http.Response('{"count":0,"unit_ios":[]}', 200);
      case '/api/v1/unit-logs':
        return http.Response(
          '{"count":1,"unit_logs":[{"uuid":"l1","level":"info",'
          '"text":"Test log message","create_datetime":"2026-01-15T12:00:00Z"}]}',
          200,
        );
      case '/api/v1/units/u1/storage':
        return http.Response('"{}"', 200);
      case '/api/v1/units/u1/env':
        if (request.headers['accept'] == 'text/plain') {
          return http.Response('MODE=test\n', 200);
        }
        return http.Response('{"MODE":"test"}', 200);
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
