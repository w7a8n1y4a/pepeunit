import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/main.dart';

void main() {
  for (final auto in [true, false]) {
    testWidgets('the overview includes the selected version with auto=$auto', (
      tester,
    ) async {
      final requests = await openInfo(tester, auto: auto);

      expect(requests, ['/api/v1/units/u1', '/api/v1/unit-io']);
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
    expect(find.text('Выбрано —'), findsOneWidget);
    expect(find.text('Ошибка'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('viewing another unit does not call the restricted endpoint', (
    tester,
  ) async {
    final requests = await openInfo(
      tester,
      owned: false,
      auto: false,
      legacyRoute: true,
    );

    expect(requests, ['/api/v1/units/u1', '/api/v1/unit-io']);
    expect(find.text('Состояние аппарата'), findsOneWidget);
    expect(find.text('Управление аппаратом'), findsNothing);
    expect(find.text('Выбрано v1'), findsOneWidget);
    expect(find.text('Устройство v0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<List<String>> openInfo(
  WidgetTester tester, {
  bool auto = true,
  bool owned = true,
  bool unresolvedTag = false,
  bool legacyRoute = false,
}) async {
  final requests = <String>[];
  final client = MockClient((request) async {
    if (request.url.path == instancePath) {
      return http.Response('{}', 200);
    }
    requests.add(request.url.path);
    expect(request.method, 'GET');
    expect(request.headers['x-auth-token'], 't');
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
            'current_tag_name': 'v0',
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
      case '/api/v1/unit-io':
        return http.Response('{"count":0,"unit_ios":[]}', 200);
      default:
        throw StateError('Unexpected request: ${request.url}');
    }
  });
  final api = PepeunitApi('https://devunit.pepeunit.com', client: client);
  final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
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
  platform.defaultRouteNameTestValue = legacyRoute
      ? '/units/u1/info'
      : '/units/u1';
  addTearDown(platform.clearDefaultRouteNameTestValue);
  await tester.pumpWidget(
    AppScope(model: model, child: const PepeunitApp(background: false)),
  );
  await tester.pumpAndSettle();
  return requests;
}
