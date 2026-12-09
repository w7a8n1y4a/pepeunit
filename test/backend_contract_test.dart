import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/navigation/pick.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/code/code_highlight.dart';
import 'package:pepeunit_client/features/code/code_modal.dart';
import 'package:pepeunit_client/features/code/code_view.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/units/unit_io_pages.dart';
import 'package:pepeunit_client/features/units/unit_signals_page.dart';
import 'package:pepeunit_client/features/units/unit_forms.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/settings_catalog.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/registry/repo.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_signal.dart';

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
  test('the instance profile uses the public peer address', () async {
    const path = '/api/v1/instance';
    final api = _api((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, path);
      return _json({'version': '1.6.0'});
    });
    expect((await api.portrait()).url, 'https://instance.example$path');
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
    'saved signals use the server and desktop bindings read fresh payloads',
    () async {
      const input = SignalInput('unit-a', 'pump', 'io-a', 'control');
      const uuid = '00000000-0000-4000-8000-000000000001';
      Map<String, Object?>? stored;
      final published = <String>[];
      final api = _api((request) async {
        expect(request.headers['x-auth-token'], 'token-a');
        switch (request.url.path) {
          case '$_root/unit-io/io-a/signals':
            if (request.method == 'GET') {
              return _json({
                'count': stored == null ? 0 : 1,
                'signals': [?stored],
              });
            }
            expect(request.method, 'POST');
            final body = (jsonDecode(request.body) as Map)
                .cast<String, Object?>();
            expect(body['uuid'], uuid);
            if (body['payload'] == '{') return http.Response('', 422);
            stored = body;
            return _json(stored!);
          case '$_root/unit-io/io-a/signals/$uuid':
            switch (request.method) {
              case 'GET':
                return _json(stored!);
              case 'PUT':
                final body = (jsonDecode(request.body) as Map)
                    .cast<String, Object?>();
                stored = {...body, 'uuid': uuid};
                return _json(stored!);
              case 'DELETE':
                stored = null;
                return http.Response('', 204);
            }
            fail('Unexpected method ${request.method}');
          case '$_root/unit-io/io-a/messages':
          case '$_root/unit-io/update-a/messages':
            published.add((jsonDecode(request.body) as Map)['state'] as String);
            return http.Response('', 204);
          case '$_root/units/unit-a/firmware/update':
            expect(request.url.queryParameters, {'latest': 'true'});
            expect(request.body, isEmpty);
            return http.Response('', 204);
          default:
            fail('Unexpected path ${request.url.path}');
        }
      });
      final store = MemoryVaultStore();
      final model = AppModel(store: store, api: (_) => api);
      addTearDown(model.dispose);
      final instance = InstanceRecord(
        url: devInstanceUrl,
        token: 'token-a',
        userUuid: 'user-a',
        active: true,
      );
      model.vault.instances.add(instance);
      final scope = model.signalScope!;
      UnitSignal signal(String payload, {bool stored = false}) => UnitSignal(
        id: uuid,
        input: input,
        name: 'Start pump',
        payload: payload,
        shortcut: 'alt + CONTROL + k',
        stored: stored,
      );
      await expectLater(
        model.saveSignal(scope, signal('{')),
        throwsA(isA<ApiException>()),
      );
      expect(model.signals, isEmpty);

      await model.saveSignal(scope, signal(' {"action":"start"} '));
      final restored = Vault.decode((await store.read()).encode());
      final binding = restored.signals[scope]!.single;
      expect(binding.shortcut, 'Ctrl+Alt+K');
      expect(binding.payload, isEmpty);
      await expectLater(
        model.setControlShortcut('Ctrl+Alt+K'),
        throwsA(isA<LocalFailure>()),
      );
      await model.saveSignal(scope, signal('{"action":"stop"}', stored: true));
      await model.fireBoundSignal(scope, model.signals.single);
      expect(published, ['{"action":"stop"}']);

      await model.fireSignal(
        scope,
        const SignalInput('unit-a', 'pump', 'update-a', 'update').preset('en')!,
      );
      await model.fireSignal(
        scope,
        UnitSignal(
          id: UnitSignal.newId(),
          input: const SignalInput('unit-a', 'pump', 'update-a', 'update'),
          name: 'Custom update',
          payload: '{"command":"Update","pu_tag_version":"v1"}',
        ),
      );
      expect(published.last, '{"command":"Update","pu_tag_version":"v1"}');
      instance.userUuid = 'user-b';
      expect(model.signals, isEmpty);
      await expectLater(
        model.fireBoundSignal(scope, binding),
        throwsA(isA<LocalFailure>()),
      );
      instance.userUuid = 'user-a';
      final saved = (await model.loadSignals(scope, input)).single;
      expect(saved.payload, '{"action":"stop"}');
      await model.deleteSignal(scope, saved);
      expect(stored, isNull);
      expect((await store.read()).signals, isEmpty);
    },
  );

  testWidgets('a phone can save a command for an input and tap it to send', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final events = <String>[];
    Map<String, Object?>? signal;
    final api = _api((request) async {
      switch (request.url.path) {
        case '$_root/units/unit-a':
          return _json({
            'uuid': 'unit-a',
            'name': 'pump',
            'creator_uuid': 'me',
          });
        case '$_root/unit-io/io-a':
          return _json({
            'uuid': 'io-a',
            'unit_uuid': 'unit-a',
            'topic_name': 'control',
            'type': 'Input',
            'creator_uuid': 'me',
          });
        case '$_root/unit-io/io-a/signals':
          if (request.method == 'GET') {
            return _json({
              'count': signal == null ? 0 : 1,
              'signals': [?signal],
            });
          }
          expect(request.method, 'POST');
          signal = (jsonDecode(request.body) as Map).cast<String, Object?>();
          expect(signal!['payload'], '{"action":"start"}');
          events.add('saved');
          return _json(signal!);
        case '$_root/unit-io/io-a/messages':
          events.add('published');
        default:
          fail('Unexpected path ${request.url.path}');
      }
      expect(jsonDecode(request.body), {'state': '{"action":"start"}'});
      return http.Response('', 204);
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
          home: UnitSignalsPage(tick: 1, unit: 'unit-a', input: 'io-a'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Новый сигнал'));
    await tester.pumpAndSettle();
    final name = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Название сигнала',
    );
    expect(name.hitTestable(), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(CodeEditor),
        matching: find.byType(TextField),
      ),
      '{"action":"start"}',
    );
    await tester.tap(find.text('Отправить'));
    await tester.pumpAndSettle();
    expect(events, ['published']);
    await tester.tap(name);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(name, 'Запуск');
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(events, ['published', 'saved']);
    final command = find.bySemanticsLabel('Запуск');
    await tester.ensureVisible(command);
    await tester.tap(command);
    await tester.pumpAndSettle();
    expect(events, ['published', 'saved', 'published']);
    expect(tester.takeException(), isNull);
  });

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
          '$_root/unit-io/io-a/signals' => _json({'count': 0, 'signals': []}),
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
      expect(
        tester.getTopLeft(scheme).dx,
        lessThan(tester.getTopLeft(value).dx),
      );
      expect(find.text('Ресурсы топика'), findsNothing);
      expect(find.textContaining('transform: kelvin'), findsNothing);
      expect(find.text(topicYaml), findsOneWidget);
      expect(find.text('{\n    "kelvin": 300.15\n}'), findsOneWidget);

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

      await tester.tap(find.text('Сигналы'));
      await tester.pumpAndSettle();
      expect(find.text('Сигналы входа'), findsOneWidget);
      await tester.tap(find.text('Новый сигнал'));
      await tester.pumpAndSettle();
      expect(find.byType(CodeEditor), findsOneWidget);
      expect(find.text(topic), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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
    'the owner browses history and opens limits in the instance workspace',
    (tester) async {
      final spans = <Duration>[];
      final api = _api((request) async {
        expect(request.headers['x-auth-token'], 't');
        switch (request.url.path) {
          case '$_root/instance/resources':
            final query = request.url.queryParameters;
            spans.add(
              DateTime.parse(query['end_datetime']!)
                  .difference(DateTime.parse(query['start_datetime']!)),
            );
            return _json([_sample]);
          case '$_root/instance/settings':
            return _json({});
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
      expect(spans, [const Duration(hours: 1)]);
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.text('2.2%'), findsOneWidget);
      expect(find.textContaining('1 КБ / 4 КБ'), findsOneWidget);

      await tester.tap(find.text('6 ч'));
      await tester.pumpAndSettle();
      expect(spans, [const Duration(hours: 1), const Duration(hours: 6)]);
      expect(find.byType(DataTable), findsOneWidget);
      expect(find.byType(CodeModal), findsNothing);

      await tester.tap(find.text('Лимиты'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
