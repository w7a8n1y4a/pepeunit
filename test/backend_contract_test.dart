import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/navigation/pick.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/code/code_highlight.dart';
import 'package:pepeunit_client/features/code/code_modal.dart';
import 'package:pepeunit_client/features/code/code_view.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/units/unit_io_links.dart';
import 'package:pepeunit_client/features/units/unit_io_page.dart';
import 'package:pepeunit_client/features/units/unit_io_settings_page.dart';
import 'package:pepeunit_client/features/units/unit_forms.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/instances/settings_catalog.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/registry/repo.dart';
import 'package:pepeunit_client/units/unit.dart';

const _root = '/api/v1';
const _sample = {
  'create_datetime': '2026-12-04T00:05:00Z',
  'cpu_percent': 2.2,
  'ram_percent': 42,
  'network_width_percent': 10,
  'pu_instance_network_speed_limit': 16777216,
  'pg_disk_percent': 20,
  'cc_disk_percent': 1,
};

PepeunitApi _api(Future<http.Response> Function(http.Request) handle) {
  final api = PepeunitApi(
    'https://instance.example',
    client: MockClient(handle),
  );
  addTearDown(api.close);
  return api;
}

http.Response _json(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  test(
    'public icon requests separate cache entries by browser origin',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response.bytes([1], 200);
      });
      addTearDown(client.close);
      final pageOrigin = kIsWeb ? Uri.base.origin : 'https://local.example';
      final remote = PepeunitApi('https://peer.example', client: client);
      final local = PepeunitApi(pageOrigin, client: client);

      expect(await remote.icon('peer'), [1]);
      expect(await local.icon('local'), [1]);
      expect(requests.map((request) => request.url.path), [
        '$_root/icons/peer',
        '$_root/icons/local',
      ]);
      expect(requests.first.url.queryParameters, {
        if (kIsWeb) 'web_origin': pageOrigin,
      });
      expect(requests.last.url.queryParameters, isEmpty);
    },
  );

  test('the instance profile uses the public peer address', () async {
    const path = '/api/v1/instance';
    final api = _api((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, path);
      return _json({'version': '1.6.0'});
    });
    expect((await api.portrait()).url, 'https://instance.example$path');
  });

  testWidgets('administrators see monitoring and only owners open log search', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final api = _api((request) async {
      requests.add(request);
      expect(request.headers['x-auth-token'], 'token');
      switch (request.url.path) {
        case '$_root/instance/dashboard':
          return _json({
            'status': {'prometheus': true},
            'metrics': [
              for (final id in ['http_requests_total', 'http_requests_status'])
                {
                  'id': id,
                  'group': 'backend',
                  'title': 'HTTP requests',
                  'unit': 'per_second',
                  'kind': 'series',
                  'series': [
                    {
                      'name': 'HTTP',
                      'points': [
                        {'timestamp': '2026-12-11T08:30:00Z', 'value': 2},
                      ],
                    },
                  ],
                },
            ],
          });
        case '$_root/instance/dashboard/logs':
          final grouped = request.url.queryParameters['view'] == 'grouped';
          return _json({
            'containers': ['backend', 'postgres'],
            'entries': grouped
                ? []
                : [
                    for (var index = 0; index < 24; index++)
                      {
                        'timestamp': '2026-12-11T08:25:00Z',
                        'container': 'backend',
                        'level': 'INFO',
                        'message': 'Previous log $index',
                      },
                    {
                      'timestamp': '2026-12-11T08:31:00Z',
                      'container': 'backend',
                      'level': 'ERROR',
                      'message': 'Recent message',
                      'traceback': 'complete\ntrace',
                    },
                    {
                      'timestamp': '2026-12-11T08:30:00Z',
                      'container': 'backend',
                      'level': 'INFO',
                      'message': 'Earlier message',
                    },
                  ],
            'groups': grouped
                ? [
                    {
                      'message': 'Grouped message',
                      'count': 4,
                      'traceback': 'representative\ntrace',
                    },
                  ]
                : [],
          });
        default:
          fail('Unexpected path ${request.url.path}');
      }
    });
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    final active = InstanceRecord(
      url: devInstanceUrl,
      token: 'token',
      role: 'Admin',
      active: true,
    );
    model.vault.instances.add(active);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: InstancePage(url: devInstanceUrl, initialSection: 'dashboard'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('HTTP-запросы в секунду'), findsOneWidget);
    expect(find.text('Журналы'), findsNothing);
    expect(requests.single.url.queryParameters, {
      'window': '1h',
      'group': 'backend',
    });
    final portrait = find.byKey(const ValueKey('instance-portrait'));
    final portraitTop = tester.getTopLeft(portrait).dy;
    final scroll = tester
        .widget<CustomScrollView>(
          find.byKey(const ValueKey('instance-dashboard-scroll')),
        )
        .controller!;
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(portrait).dy, portraitTop);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();

    active.role = 'Owner';
    model.notifyListeners();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Журналы'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('instance-dashboard-scroll')),
      findsNothing,
    );
    expect(find.text('Журнал инстанса'), findsNothing);
    final console = find.byKey(const ValueKey('instance-log-console'));
    expect(tester.getBottomRight(console).dy, greaterThan(540));
    expect(tester.widget<ListView>(console).controller, same(scroll));
    expect(
      tester
          .getRect(find.byKey(const ValueKey('instance-content-scrollbar')))
          .right,
      800,
    );
    final earlier = find.textContaining('Earlier message', findRichText: true);
    final recent = find.textContaining('Recent message', findRichText: true);
    expect(tester.getCenter(earlier).dy, lessThan(tester.getCenter(recent).dy));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(portrait),
        scrollDelta: const Offset(0, -80),
      ),
    );
    await tester.pumpAndSettle();
    expect(scroll.offset, 80);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(requests.last.url.queryParameters['levels'], isNull);
    final trace = find.byTooltip('Стек ошибки');
    await tester.ensureVisible(trace);
    await tester.tap(trace);
    await tester.pumpAndSettle();
    final modal = find.byType(CodeModal);
    expect(tester.widget<CodeModal>(modal).copy(), 'complete\ntrace');
    Navigator.of(tester.element(modal)).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Backend').last);
    await tester.pumpAndSettle();
    expect(find.text('Все контейнеры'), findsNothing);
    await tester.tap(find.text('postgres'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Все уровни'));
    await tester.pumpAndSettle();
    final filters = find.byType(Dialog);
    Finder level(String label) => find.descendant(
      of: filters,
      matching: find.widgetWithText(CatalogButton, label),
    );
    await tester.tap(level('Все уровни'));
    await tester.pumpAndSettle();
    await tester.tap(level('ERROR'));
    await tester.tap(level('CRITICAL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Полный журнал'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('По группам'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Поиск по тексту'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'timeout');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(requests.last.url.queryParameters, {
      'window': '1h',
      'source': 'docker',
      'container': 'postgres',
      'search': 'timeout',
      'levels': 'ERROR,CRITICAL',
      'view': 'grouped',
    });
    expect(find.text('×4'), findsOneWidget);
    await tester.ensureVisible(trace);
    await tester.tap(trace);
    await tester.pumpAndSettle();
    expect(tester.widget<CodeModal>(modal).copy(), 'representative\ntrace');
    Navigator.of(tester.element(modal)).pop();
    await tester.pumpAndSettle();
    final beforeRefresh = requests.length;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(requests.length, beforeRefresh + 1);
    expect(requests.last.url.queryParameters['container'], 'postgres');
    expect(tester.takeException(), isNull);
  });

  test(
    'manifest tools upload unit.yml and read validation paths and UTF-8',
    () async {
      final api = _api((request) async {
        expect(request.method, 'POST');
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        expect(request.body, contains('name="file"; filename="unit.yml"'));
        expect(request.body, contains('contract_version: v1'));
        switch (request.url.path) {
          case '$_root/manifests/validate':
            expect(request.headers['x-auth-token'], isNull);
            return _json([
              {
                'path': ['input', 'value', 0],
                'message': 'Field required',
                'error_code': 385120,
              },
            ]);
          case '$_root/manifests/readme':
            expect(request.headers['x-auth-token'], 't');
            return http.Response.bytes(utf8.encode('# Датчик\n'), 200);
          default:
            fail('Unexpected path ${request.url.path}');
        }
      });
      final yaml = Uint8List.fromList(utf8.encode('contract_version: v1\n'));
      final issues = await api.validateManifest(null, yaml);
      expect(issues.single.path, ['input', 'value', 0]);
      expect(issues.single.code, 385120);
      expect(await api.manifestReadme('t', yaml), '# Датчик\n');
    },
  );

  test(
    'the manual preview carries the patch and returns schema warnings',
    () async {
      final patch = {
        'is_auto_update_unit': false,
        'repository_tag_uuid': 'tag-def',
        'target_firmware_asset': 'linux.zip',
      };
      final api = _api((request) async {
        expect(request.url.path, '$_root/units/u1/firmware/preview');
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), patch);
        return _json({
          'selected_tag_name': 'abc',
          'target_tag_name': 'def',
          'warnings': [
            {
              'kind': 'type_changed',
              'path': ['output', 'value'],
              'before_type': 'int',
              'after_type': 'string',
            },
          ],
        });
      });
      final preview = await api.checkManualUpdate('t', 'u1', patch);
      expect(preview.selectedTag, 'abc');
      expect(preview.targetTag, 'def');
      expect(preview.warnings.single.path, ['output', 'value']);
      expect(preview.warnings.single.afterType, 'string');
    },
  );

  testWidgets(
    'manual settings wait for confirmation when the contract changes',
    (tester) async {
      const unit = {
        'uuid': 'u1',
        'name': 'pump',
        'creator_uuid': 'me',
        'repo_uuid': 'r1',
        'is_auto_update_unit': false,
        'target_branch': 'main',
        'selected_tag_name': 'old',
        'target_repository_tag_uuid': 'tag-old',
        'selected_repository_tag_uuid': 'tag-old',
        'target_firmware_asset': 'linux.zip',
      };
      var saved = 0;
      var name = 'pump';
      var renamed = 0;
      var visibility = 'Private';
      var visibilitySaved = 0;
      Map<String, Object?> currentUnit() => {
        ...unit,
        'name': name,
        'visibility_level': visibility,
      };
      final api = _api((request) async {
        if (request.method == 'GET' && request.url.path == '$_root/units/u1') {
          return _json(currentUnit());
        }
        if (request.method == 'GET' && request.url.path == '$_root/repos/r1') {
          return _json({
            'uuid': 'r1',
            'branches': ['main'],
          });
        }
        final body = jsonDecode(request.body) as Map;
        if (body.containsKey('name')) {
          expect(request.method, 'PATCH');
          expect(request.url.path, '$_root/units/u1');
          expect(body, {'name': 'pump-new'});
          name = body['name'] as String;
          renamed++;
          return _json(currentUnit());
        }
        if (body.containsKey('visibility_level')) {
          expect(request.method, 'PATCH');
          expect(request.url.path, '$_root/units/u1');
          expect(body, {'visibility_level': 'Public'});
          visibility = body['visibility_level'] as String;
          visibilitySaved++;
          return _json(currentUnit());
        }
        expect(body['repository_tag_uuid'], 'tag-new');
        expect(body['target_firmware_asset'], 'launch.zip');
        if (request.method == 'POST') {
          expect(request.url.path, '$_root/units/u1/firmware/preview');
          return _json({
            'selected_tag_name': 'old',
            'target_tag_name': 'new',
            'warnings': [
              {
                'kind': 'removed',
                'path': ['output', 'value'],
              },
            ],
          });
        }
        expect(request.method, 'PATCH');
        expect(request.url.path, '$_root/units/u1');
        saved++;
        return _json({
          ...currentUnit(),
          'selected_tag_name': 'new',
          'target_repository_tag_uuid': 'tag-new',
          'selected_repository_tag_uuid': 'tag-new',
          'target_firmware_asset': 'launch.zip',
        });
      });
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          userUuid: 'me',
          active: true,
        ),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const UnitSettingsPage(uuid: 'u1'),
          ),
          GoRoute(
            path: '/units/new/versions',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => givePick(
                  context,
                  const RepoTag(
                    uuid: 'tag-new',
                    tag: 'new',
                    branches: ['main'],
                    hasRelease: true,
                    assetCount: 1,
                  ),
                ),
                child: const Text('Select tag'),
              ),
            ),
          ),
          GoRoute(
            path: '/units/new/asset',
            builder: (context, state) {
              expect(state.uri.queryParameters['tag_uuid'], 'tag-new');
              return Scaffold(
                body: TextButton(
                  onPressed: () => givePick(context, 'launch.zip'),
                  child: const Text('Select asset'),
                ),
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      Finder releaseChoice(String label) =>
          find.widgetWithText(DetailLink, label);

      final version = releaseChoice('old');
      await tester.ensureVisible(version);
      await tester.tap(version);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select tag'));
      await tester.pumpAndSettle();
      final asset = releaseChoice('Выбрать файл релиза');
      await tester.ensureVisible(asset);
      await tester.tap(asset);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select asset'));
      await tester.pumpAndSettle();

      final nameInput = find.byKey(const ValueKey('unit-name'));
      await tester.ensureVisible(nameInput);
      await tester.enterText(nameInput, 'pump-new');
      await tester.pump();
      final saveName = find.text('Сохранить имя');
      expect(
        tester.getSize(nameInput).height,
        tester.getSize(find.widgetWithText(TextButton, 'Сохранить имя')).height,
      );
      final visibilityButton = find.text('Публичный');
      await tester.ensureVisible(visibilityButton);
      await tester.tap(visibilityButton);
      await tester.pumpAndSettle();
      expect(visibilitySaved, 1);
      expect(find.text('Видимость сохранена.'), findsOneWidget);
      expect(
        tester.widget<DetailLink>(releaseChoice('launch.zip')).onPressed,
        isNotNull,
      );
      expect(tester.widget<TextField>(nameInput).controller!.text, 'pump-new');

      await tester.ensureVisible(saveName);
      await tester.tap(saveName);
      await tester.pumpAndSettle();
      expect(find.text('Имя сохранено.'), findsOneWidget);
      expect(
        tester.widget<DetailLink>(releaseChoice('new')).onPressed,
        isNotNull,
      );
      expect(renamed, 1);
      expect(saved, 0);

      await tester.ensureVisible(nameInput);
      await tester.enterText(nameInput, 'pump-draft');
      await tester.pump();
      final save = find.bySemanticsLabel('Сохранить параметры обновления');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Изменения контракта'), findsOneWidget);
      expect(saved, 0);
      await tester.tap(find.bySemanticsLabel('Закрыть'));
      await tester.pumpAndSettle();
      expect(saved, 0);

      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CodeModal),
          matching: find.text('Сохранить'),
        ),
      );
      await tester.pumpAndSettle();
      expect(saved, 1);
      expect(name, 'pump-new');
      expect(
        tester.widget<TextField>(nameInput).controller!.text,
        'pump-draft',
      );
    },
  );

  test(
    'input state writes use one request and surface validation errors',
    () async {
      final paths = <String>[];
      final api = _api((request) async {
        final path = request.url.path;
        paths.add(path);
        final body = jsonDecode(request.body) as Map;
        expect(path, '$_root/unit-io/io1/state');
        expect(request.method, 'PATCH');
        if (body['state'] == 'bad') return http.Response('', 422);
        expect(body, {'state': ' 42 '});
        return _json({
          'uuid': 'io1',
          'state': ' 42 ',
          'last_message_error': null,
        });
      });
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(url: devInstanceUrl, token: 't', active: true),
      );

      await expectLater(
        model.setInputState('io1', 'bad'),
        throwsA(isA<ApiException>()),
      );
      expect(paths, ['$_root/unit-io/io1/state']);
      final sent = await model.setInputState('io1', ' 42 ');
      expect(sent.state, ' 42 ');
      expect(paths, ['$_root/unit-io/io1/state', '$_root/unit-io/io1/state']);
    },
  );

  test(
    'dashboard commands and firmware updates use their distinct endpoints',
    () async {
      final paths = <String>[];
      final api = _api((request) async {
        final path = request.url.path;
        paths.add(path);
        expect(request.method, 'POST');
        expect(request.headers['x-auth-token'], 'token-a');
        switch (path) {
          case '$_root/unit-io/io-a/messages':
            expect(jsonDecode(request.body), {'state': '{"action":"start"}'});
          case '$_root/units/unit-a/firmware/update':
            expect(request.url.queryParameters, {'latest': 'true'});
            expect(request.body, isEmpty);
          default:
            fail('Unexpected path $path');
        }
        return http.Response('', 204);
      });
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      final instance = InstanceRecord(
        url: devInstanceUrl,
        token: 'token-a',
        userUuid: 'user-a',
        active: true,
      );
      model.vault.instances.add(instance);
      final scope = model.controlScope!;
      Future<void> send() => model.fireDashboardControl(
        scope,
        'tile',
        'button',
        'io-a',
        '{"action":"start"}',
      );
      await Future.wait([send(), send()]);
      await model.requestUnitFirmwareUpdate('unit-a');
      instance.userUuid = 'user-b';
      await expectLater(send(), throwsA(isA<LocalFailure>()));
      expect(paths, [
        '$_root/unit-io/io-a/messages',
        '$_root/units/unit-a/firmware/update',
      ]);
    },
  );

  test(
    'dashboard Update uses the selected firmware and deduplicates sends',
    () async {
      final requests = <String>[];
      final api = _api((request) async {
        final route = '${request.method} ${request.url.path}';
        requests.add(route);
        expect(request.headers['x-auth-token'], 'token-a');
        switch (route) {
          case 'GET $_root/unit-io/update-io':
            return _json({
              'uuid': 'update-io',
              'unit_uuid': 'coordinator',
              'creator_uuid': 'user-a',
              'type': 'Input',
              'topic_name': 'update',
              'is_data_pipe_active': false,
            });
          case 'POST $_root/units/coordinator/firmware/update':
            expect(request.url.queryParameters, isEmpty);
            expect(request.body, isEmpty);
            return http.Response('', 204);
          default:
            fail('Unexpected request $route');
        }
      });
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 'token-a',
          userUuid: 'user-a',
          active: true,
        ),
      );

      final scope = model.controlScope!;
      Future<void> send() =>
          model.fireDashboardFirmwareUpdate(scope, 'tile', 'update-io');
      await Future.wait([send(), send()]);
      expect(requests, [
        'GET $_root/unit-io/update-io',
        'POST $_root/units/coordinator/firmware/update',
      ]);
    },
  );

  test(
    'dashboard Update rechecks its target and session before sending',
    () async {
      final instance = InstanceRecord(
        url: devInstanceUrl,
        token: 'token-a',
        userUuid: 'user-a',
        active: true,
      );
      final io = {
        'uuid': 'update-io',
        'unit_uuid': 'coordinator',
        'creator_uuid': 'user-a',
        'type': 'Input',
        'topic_name': 'update',
      };
      var changeSession = false;
      final api = _api((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '$_root/unit-io/update-io');
        if (changeSession) instance.token = 'new-token';
        return _json(io);
      });
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(instance);
      final scope = model.controlScope!;
      Future<void> send() =>
          model.fireDashboardFirmwareUpdate(scope, 'tile', 'update-io');

      io['topic_name'] = 'reset';
      await expectLater(send(), throwsA(isA<LocalFailure>()));
      io['topic_name'] = 'update';
      io['creator_uuid'] = 'another-user';
      await expectLater(send(), throwsA(isA<LocalFailure>()));
      io['creator_uuid'] = 'user-a';
      changeSession = true;
      await expectLater(send(), throwsA(isA<LocalFailure>()));
    },
  );

  testWidgets(
    'a private topic keeps the overview navigation while opening access',
    (tester) async {
      const topic = 'weather_temperature';
      const topicYaml =
          '$topic:\n  type: object\n  fields:\n'
          '    kelvin:\n      type: float\n      unit: K';
      const valueTypeYaml =
          'type: object\nfields:\n'
          '  kelvin:\n    type: float\n    unit: K';
      var schemaAvailable = true;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final api = _api(
        (request) async => switch (request.url.path) {
          '$_root/unit-io/io-a' => _json({
            'uuid': 'io-a',
            'creator_uuid': 'me',
            'unit_uuid': 'unit-a',
            'type': 'Input',
            'visibility_level': 'Private',
            'topic_name': topic,
            'last_update_datetime': '2026-12-09T08:22:05Z',
            'is_data_pipe_active': true,
            'data_pipe_yml': 'version: 1\ntransform: kelvin',
            'state': '{"kelvin": 300.15}',
          }),
          '$_root/unit-io/io-a/schema' when schemaAvailable => _json({
            'yaml': topicYaml,
            'value_type_yaml': valueTypeYaml,
          }),
          '$_root/unit-io/io-a/schema' => http.Response('', 404),
          '$_root/units/unit-a' => _json({
            'uuid': 'unit-a',
            'creator_uuid': 'me',
            'name': 'Метеостанция',
          }),
          '$_root/permissions' => _json({'count': 0, 'permissions': []}),
          '$_root/units' => _json({'count': 0, 'units': []}),
          _ => throw StateError('Unexpected URL ${request.url.path}'),
        },
      );
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          userUuid: 'me',
          active: true,
        ),
      );
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(
            home: UnitIoPage(unitUuid: 'unit-a', uuid: 'io-a'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(topic), findsOneWidget);
      expect(find.textContaining('2026.12.09 08:22'), findsOneWidget);
      final scheme = find.text('Контракт топика');
      final value = find.text('Последнее значение');
      expect(tester.getTopLeft(value).dx, tester.getTopLeft(scheme).dx);
      expect(
        tester.getTopLeft(value).dy,
        lessThan(tester.getTopLeft(scheme).dy),
      );
      expect(find.text('Ресурсы топика'), findsNothing);
      expect(find.textContaining('transform: kelvin'), findsNothing);
      final previews = tester.widgetList<CodeView>(find.byType(CodeView));
      expect(previews.map((view) => view.layout.text), [
        '{\n    "kelvin": 300.15\n}',
        topicYaml,
      ]);

      await tester.tap(find.text('Типизация'));
      await tester.pumpAndSettle();
      expect(find.text('Тип данных'), findsOneWidget);
      final type = tester.widget<CodeView>(find.byType(CodeView));
      expect(type.language, CodeLanguage.yaml);
      expect(type.layout.text, valueTypeYaml);

      schemaAvailable = false;
      await tester.tap(find.text('Обновить'));
      await tester.pumpAndSettle();
      expect(
        find.text('Инстанс пока не передаёт схему топика.'),
        findsOneWidget,
      );
      expect(find.byType(CodeView), findsNothing);

      await tester.tap(find.text('Доступы'));
      await tester.pumpAndSettle();
      expect(find.text(topic), findsOneWidget);
      expect(find.text('Обзор'), findsOneWidget);
      expect(value, findsNothing);
      expect(find.text('Доступ к топику'), findsOneWidget);
      await tester.tap(find.text('Выдать доступ'));
      await tester.pumpAndSettle();
      expect(find.text('Пользователь'), findsOneWidget);
      expect(find.text('Аппарат'), findsOneWidget);

      await tester.tap(find.text('Связи'));
      await tester.pumpAndSettle();
      expect(find.text(topic), findsOneWidget);
      expect(find.text('Подключить выход'), findsOneWidget);
      expect(find.text('Доступ к топику'), findsNothing);

      expect(find.text('Сигналы'), findsNothing);
      expect(find.text(topic), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('input links count topics across device pages', () async {
    final offsets = <int>[];
    final api = _api((request) async {
      expect(request.headers['x-auth-token'], 'token');
      final query = request.url.queryParameters;
      if (request.method == 'DELETE') {
        expect(request.url.path, '$_root/io-links');
        expect(query, {'input_uuid': 'in-a', 'output_uuid': 'out-1-0'});
        return http.Response('', 204);
      }
      expect(request.url.path, '$_root/units');
      expect(query['unit_io_input_uuid'], 'in-a');
      expect(query['is_include_output_unit_ios'], 'true');
      final offset = int.parse(query['offset']!);
      offsets.add(offset);
      final end = offset == 0 ? 2 : 3;
      return _json({
        'count': 3,
        'units': [
          for (var index = offset; index < end; index++)
            {
              'uuid': 'unit-$index',
              'name': 'Unit $index',
              'unit_ios': [
                for (var item = 0; item <= index; item++)
                  {'uuid': 'out-$index-$item', 'type': 'Output'},
              ],
            },
        ],
      });
    });
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(url: devInstanceUrl, token: 'token', active: true),
    );
    final links = UnitIoLinks(
      model,
      UnitIo.fromJson({'uuid': 'in-a', 'type': 'Input'}),
    );
    expect(await links.count(), 6);
    final rows = await links.load();
    expect(rows.map((row) => row.unitName), [
      'Unit 0',
      'Unit 1',
      'Unit 1',
      'Unit 2',
      'Unit 2',
      'Unit 2',
    ]);
    expect(offsets, [0, 2, 0, 2]);
    await links.remove(rows[1].io);
  });

  testWidgets('an output lists connected inputs and removes the chosen link', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final inputs = {
      'in-a': (unit: 'unit-a', name: 'Relay', topic: 'set_mode'),
      'in-b': (unit: 'unit-b', name: 'Display', topic: 'set_label'),
      'in-c': (unit: 'unit-a', name: 'Relay', topic: 'set_timeout'),
    };
    final pages = <(int offset, int limit)>[];
    final unitLookups = <List<String>>[];
    final deletions = <String>[];
    var denyDeletion = true;
    final api = _api((request) async {
      expect(request.headers['x-auth-token'], 'token');
      final query = request.url.queryParameters;
      switch ((request.method, request.url.path)) {
        case ('GET', '$_root/unit-io/out-a'):
          return _json({
            'uuid': 'out-a',
            'creator_uuid': 'me',
            'unit_uuid': 'source',
            'type': 'Output',
            'visibility_level': 'Public',
            'topic_name': 'weather',
          });
        case ('GET', '$_root/unit-io/out-a/schema'):
          return http.Response('', 404);
        case ('GET', '$_root/units/source'):
          return _json({'uuid': 'source', 'name': 'Weather station'});
        case ('GET', '$_root/unit-io'):
          expect(request.url.queryParametersAll['type'], ['Input']);
          if (query['unit_uuid'] == 'unit-a') {
            return _json({
              'count': 1,
              'unit_ios': [
                {
                  'uuid': 'in-new',
                  'unit_uuid': 'unit-a',
                  'type': 'Input',
                  'topic_name': 'set_target',
                },
              ],
            });
          }
          expect(query['output_uuid'], 'out-a');
          final offset = int.parse(query['offset']!);
          final limit = int.parse(query['limit']!);
          pages.add((offset, limit));
          return _json({
            'count': inputs.length,
            'unit_ios': [
              for (final entry in inputs.entries.skip(offset).take(limit))
                {
                  'uuid': entry.key,
                  'unit_uuid': entry.value.unit,
                  'type': 'Input',
                  'topic_name': entry.value.topic,
                },
            ],
          });
        case ('GET', '$_root/units'):
          if (!request.url.queryParametersAll.containsKey('uuids')) {
            return _json({
              'count': 1,
              'units': [
                {'uuid': 'unit-a', 'name': 'Relay'},
              ],
            });
          }
          final uuids = request.url.queryParametersAll['uuids']!;
          unitLookups.add(uuids);
          return _json({
            'count': uuids.length,
            'units': [
              for (final uuid in uuids)
                {
                  'uuid': uuid,
                  'name': inputs.values
                      .firstWhere((input) => input.unit == uuid)
                      .name,
                },
            ],
          });
        case ('POST', '$_root/io-links/validate'):
          expect(jsonDecode(request.body), {
            'output_uuid': 'out-a',
            'input_uuid': 'in-new',
          });
          return _json({
            'compatible': true,
            'depends_on_value': false,
            'path': [],
          });
        case ('POST', '$_root/io-links'):
          expect(jsonDecode(request.body), {
            'output_uuid': 'out-a',
            'input_uuid': 'in-new',
          });
          inputs['in-new'] = (
            unit: 'unit-a',
            name: 'Relay',
            topic: 'set_target',
          );
          return http.Response('', 204);
        case ('DELETE', '$_root/io-links'):
          expect(query['output_uuid'], 'out-a');
          final input = query['input_uuid']!;
          deletions.add(input);
          if (denyDeletion) return http.Response('', 403);
          expect(inputs.remove(input), isNotNull);
          return http.Response('', 204);
        default:
          fail('Unexpected ${request.method} ${request.url}');
      }
    });
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 'token',
        userUuid: 'me',
        active: true,
      ),
    );
    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      pagination: 2,
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: UnitIoPage(unitUuid: 'source', uuid: 'out-a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(pages, [(0, 1)]);
    expect(unitLookups, isEmpty);
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Связи'));
    await tester.pumpAndSettle();
    expect(find.text('Связи выхода'), findsOneWidget);
    expect(pages, [(0, 1), (0, 2), (2, 2)]);
    expect(unitLookups, [
      unorderedEquals(['unit-a', 'unit-b']),
    ]);
    expect(find.text('Relay'), findsNWidgets(2));
    expect(find.text('Display'), findsOneWidget);
    expect(find.text('set_timeout'), findsOneWidget);
    expect(find.text('Подключить выход'), findsNothing);

    Future<void> remove(String topic) async {
      final row = find.ancestor(
        of: find.text(topic),
        matching: find.byType(ListTile),
      );
      final button = find.descendant(
        of: row,
        matching: find.bySemanticsLabel('Удалить связь'),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await remove('set_label');
    expect(deletions, ['in-b']);
    expect(find.byType(CatalogError), findsOneWidget);
    expect(find.text('set_label'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    denyDeletion = false;
    await remove('set_label');
    expect(find.text('set_label'), findsNothing);
    expect(find.text('2'), findsOneWidget);
    await remove('set_mode');
    await remove('set_timeout');
    expect(deletions, ['in-b', 'in-b', 'in-a', 'in-c']);
    expect(find.text('Подключённых входов нет'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);

    await tester.tap(find.text('Подключить к входу'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    final dialog = find.byType(Dialog);
    expect(
      find.descendant(of: dialog, matching: find.text('weather')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('connection-unit:unit-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connection-topic:in-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать связь'));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.text('set_target'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final format in [
    (
      field: 'type: string\n  nullable: true',
      label: 'JSON',
      text: ' null ',
      wire: 'null',
    ),
    (field: 'type: string', label: 'Текст', text: ' Test\n ', wire: ' Test\n '),
    (field: 'type: bytes', label: 'HEX', text: 'BE EF', wire: 'vu8='),
    (field: 'type: bytes', label: 'Base64', text: ' v u 8 = ', wire: 'vu8='),
  ]) {
    testWidgets('input topic sends ${format.label} using the topic contract', (
      tester,
    ) async {
      final narrow = format.label == 'JSON';
      tester.view.physicalSize = narrow
          ? const Size(375, 812)
          : const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final sent = <Object?>[];
      final api = _api((request) async {
        switch (request.url.path) {
          case '$_root/unit-io/io-a':
            return _json({
              'uuid': 'io-a',
              'creator_uuid': 'me',
              'unit_uuid': 'unit-a',
              'type': 'Input',
              'visibility_level': 'Public',
              'topic_name': 'receiver',
            });
          case '$_root/unit-io/io-a/schema':
            return _json({
              'yaml': 'receiver:\n  ${format.field}',
              'value_type_yaml': format.field,
            });
          case '$_root/unit-io/io-a/messages':
            expect(request.method, 'POST');
            sent.add(jsonDecode(request.body));
            return http.Response('', 204);
          case '$_root/units':
            return _json({'count': 0, 'units': []});
          default:
            throw StateError('Unexpected URL ${request.url.path}');
        }
      });
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          userUuid: 'me',
          active: true,
        ),
      );
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(
            home: UnitIoPage(unitUuid: 'unit-a', uuid: 'io-a'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (narrow) {
        await tester.tap(find.bySemanticsLabel('Раздел топика'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Отправка'));
      await tester.pumpAndSettle();
      if (format.label == 'HEX') {
        await tester.tap(find.bySemanticsLabel('Формат байтов'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('HEX'));
        await tester.pumpAndSettle();
      }
      final editor = find.byType(TextField);
      final decoration = tester.widget<TextField>(editor).decoration;
      expect(decoration?.labelText, format.label);
      expect(decoration?.floatingLabelBehavior, FloatingLabelBehavior.always);
      final caption = find.descendant(
        of: editor,
        matching: find.text(format.label),
      );
      final contents = find.descendant(
        of: editor,
        matching: find.byType(EditableText),
      );
      expect(
        tester.getBottomLeft(caption).dy,
        lessThan(tester.getTopLeft(contents).dy),
      );
      if (format.label != 'Текст') {
        await tester.enterText(editor, '!');
        await tester.tap(find.text('Отправить'));
        await tester.pumpAndSettle();
        expect(find.text('Проверьте формат сообщения.'), findsOneWidget);
        expect(sent, isEmpty);
      }
      await tester.enterText(editor, format.text);
      await tester.tap(find.text('Отправить'));
      await tester.pumpAndSettle();
      expect(sent, [
        {'state': format.wire},
      ]);
      expect(find.text('Сообщение отправлено.'), findsOneWidget);
    });
  }

  for (final input in [true, false]) {
    testWidgets(
      'settings autosave only the changed field for ${input ? 'an input' : 'an output'}',
      (tester) async {
        final patches = <Object?>[];
        final io = <String, Object?>{
          'uuid': 'io-a',
          'creator_uuid': 'me',
          'type': input ? 'Input' : 'Output',
          'visibility_level': 'Internal',
          'is_rewritable_input': false,
          'max_connections': 10,
        };
        final api = _api((request) async {
          expect(request.url.path, '$_root/unit-io/io-a');
          if (request.method == 'GET') return _json(io);
          expect(request.method, 'PATCH');
          final patch = jsonDecode(request.body) as Map<String, Object?>;
          patches.add(patch);
          if (patch['visibility_level'] == 'Public') {
            return http.Response('{}', 422);
          }
          io.addAll(patch);
          return _json(io);
        });
        final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
        addTearDown(model.dispose);
        model.vault.instances.add(
          InstanceRecord(
            url: devInstanceUrl,
            token: 't',
            userUuid: 'me',
            active: true,
          ),
        );
        await tester.pumpWidget(
          AppScope(
            model: model,
            child: const MaterialApp(home: UnitIoSettingsPage(uuid: 'io-a')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Максимум связей'), findsNothing);
        final current = find.widgetWithText(CatalogButton, 'Внутренний');
        expect(tester.widget<CatalogButton>(current).selected, isTrue);
        expect(find.text('Сохранить'), findsNothing);
        final private = find.widgetWithText(CatalogButton, 'Приватный');
        await tester.tap(private);
        await tester.pumpAndSettle();
        expect(patches, [
          {'visibility_level': 'Private'},
        ]);
        expect(tester.widget<CatalogButton>(private).selected, isTrue);
        final rewrite = find.widgetWithText(
          SwitchListTile,
          'Разрешить перезапись входа',
        );
        if (input) {
          expect(tester.widget<SwitchListTile>(rewrite).value, isFalse);
          await tester.tap(rewrite);
          await tester.pumpAndSettle();
          expect(tester.widget<SwitchListTile>(rewrite).value, isTrue);
        } else {
          expect(rewrite, findsNothing);
        }
        expect(patches, [
          {'visibility_level': 'Private'},
          if (input) {'is_rewritable_input': true},
        ]);
        await tester.tap(find.widgetWithText(CatalogButton, 'Публичный'));
        await tester.pumpAndSettle();
        expect(patches.last, {'visibility_level': 'Public'});
        expect(tester.widget<CatalogButton>(private).selected, isTrue);
        expect(find.byType(CatalogError), findsOneWidget);
      },
    );
  }

  test(
    'link preview distinguishes conditional matches from incompatibility',
    () async {
      final api = _api((request) async {
        expect(request.url.path, '$_root/io-links/validate');
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map;
        expect(body['output_uuid'], 'output');
        final conditional = body['input_uuid'] == 'number';
        return _json({
          'compatible': conditional,
          'depends_on_value': conditional,
          'path': ['data', 'value'],
          'issue': conditional ? null : 'type',
        });
      });
      final conditional = await api.checkLinkCompatibility(
        't',
        outputUuid: 'output',
        inputUuid: 'number',
      );
      expect(conditional.compatible, isTrue);
      expect(conditional.dependsOnValue, isTrue);
      expect(conditional.path, ['data', 'value']);
      final incompatible = await api.checkLinkCompatibility(
        't',
        outputUuid: 'output',
        inputUuid: 'other',
      );
      expect(incompatible.compatible, isFalse);
      expect(incompatible.issue, 'type');
    },
  );

  test(
    'DataPipe uses the topic in the path for configuration and samples',
    () async {
      final api = _api((request) async {
        switch (request.url.path) {
          case '$_root/data-pipes/validate':
            expect(request.method, 'POST');
            expect(request.url.queryParameters['uuid'], 'io1');
            expect(request.body, contains('name="data"; filename="pipe.yml"'));
            return _json([]);
          case '$_root/data-pipes/io1/config':
            expect(request.method, 'PUT');
            expect(request.url.hasQuery, isFalse);
            expect(request.body, contains('name="data"; filename="pipe.yml"'));
            return http.Response('', 204);
          case '$_root/data-pipes/io1/samples/csv':
            expect(request.method, 'POST');
            expect(request.url.hasQuery, isFalse);
            expect(request.body, contains('name="data"; filename="pipe.csv"'));
            return http.Response('', 204);
          case '$_root/data-pipes/io1/samples':
            expect(request.method, 'GET');
            expect(request.url.queryParameters.containsKey('uuid'), isFalse);
            expect(request.url.queryParameters['type'], 'LastValue');
            return _json({
              'count': 1,
              'pipe_data': [
                {
                  'unit_io_uuid': 'io1',
                  'state': '42',
                  'last_update_datetime': '2026-12-04T03:00:00Z',
                },
              ],
            });
          default:
            fail('Unexpected path ${request.url.path}');
        }
      });
      expect(await api.checkPipe('t', Uint8List(1), uuid: 'io1'), isEmpty);
      await api.setPipe('t', 'io1', Uint8List(1));
      await api.uploadPipeCsv('t', 'io1', Uint8List(1));
      final last = await api.pipeData(
        token: 't',
        uuid: 'io1',
        type: 'LastValue',
        offset: 0,
        limit: 1,
      );
      expect(last.rows.single.text, '42');
      expect(last.rows.single.time, '2026-12-04T03:00:00Z');
    },
  );

  test('a repository exposes the manifest found by the backend', () {
    final repo = RegistryRepo.fromJson({
      'is_have_front_unit_yml': true,
      'front_unit_yml_search': {
        'name': 'Temperature probe',
        'type': 'sensor',
        'description': 'Measures temperature',
        'platforms': ['Micropython'],
      },
    });
    expect(repo.hasManifest, isTrue);
    expect(repo.manifest?.platforms, ['Micropython']);
    expect(
      repoSummaries(repo, 'en').any(
        (page) =>
            page.title == 'unit.yml' &&
            page.lines.contains('Temperature probe'),
      ),
      isTrue,
    );
  });

  test(
    'resource limits round trip as exact positive 64-bit JSON integers',
    () async {
      const key = 'pu_instance_network_monthly_traffic_limit';
      const max = '9223372036854775807';
      final field = settingCategory('resource-limits')!.fields
          .firstWhere((f) => f.key == key);
      final value = BigInt.parse(max);
      expect(parseSetting(field, max), value);
      expect(parseSetting(field, '9223372036854775808'), isNull);
      expect(parseSetting(field, '0'), isNull);
      final api = _api((request) async {
        expect(request.url.path, '$_root/instance/settings');
        if (request.method == 'PATCH') expect(request.body, '{"$key":$max}');
        return http.Response('{"$key":$max}', 200);
      });
      expect((await api.settings('t'))[key], value);
      expect((await api.patchSettings('t', {key: value}))[key], value);
    },
  );

  test(
    'resource history sends UTC timestamps and parses usage measures',
    () async {
      final api = _api((request) async {
        expect(request.url.path, '$_root/instance/resources');
        expect(request.url.queryParameters, {
          'start_datetime': '2026-12-04T00:00:00.000Z',
          'end_datetime': '2026-12-04T01:00:00.000Z',
        });
        return _json([_sample]);
      });
      final samples = await api.instanceResources(
        't',
        start: DateTime.parse('2026-12-04T03:00:00+03:00'),
        end: DateTime.parse('2026-12-04T04:00:00+03:00'),
      );
      expect(samples.single.cpuPercent, 2.2);
      expect(samples.single.networkBytesPerSecondLimit, 16777216);
    },
  );

  testWidgets(
    'the owner sees current usage and opens the resource limit settings',
    (tester) async {
      final api = _api((request) async {
        expect(request.headers['x-auth-token'], 't');
        switch (request.url.path) {
          case '$_root/instance/settings':
            return _json({});
          case '$_root/instance/storage':
            return _json({
              'postgres': {'used_bytes': 2048, 'limit_bytes': 8192},
              'clickhouse': {'used_bytes': 3072, 'limit_bytes': 12288},
            });
          case '$_root/instance/traffic':
            return _json({
              'period_start': '2026-12-01T00:00:00Z',
              'period_end': '2027-01-01T00:00:00Z',
              'sampled_minutes': 240,
              'elapsed_minutes': 300,
              'estimated_bytes': 1024,
              'limit_bytes': 4096,
              'limit_percent': 25,
            });
          default:
            fail('Unexpected path ${request.url.path}');
        }
      });
      final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          role: 'Owner',
          active: true,
        ),
      );
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(
            home: InstancePage(
              url: devInstanceUrl,
              initialSection: 'resources',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('1 КБ / 4 КБ'), findsOneWidget);
      expect(find.textContaining('2 КБ / 8 КБ'), findsOneWidget);
      expect(find.textContaining('3 КБ / 12 КБ'), findsOneWidget);
      expect(find.text('Осталось 6 КБ'), findsOneWidget);
      expect(find.text('Осталось 9 КБ'), findsOneWidget);
      expect(find.text('Обновить'), findsNothing);
      expect(find.text('Обновить трафик'), findsNothing);
      expect(find.byType(DataTable), findsNothing);
      expect(find.byType(CodeModal), findsNothing);

      final edit = find.text('Настроить лимиты');
      await tester.ensureVisible(edit);
      await tester.pump();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
