import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/units/unit_forms.dart';
import 'package:pepeunit_client/features/units/unit_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/registry/repo.dart';
import 'package:pepeunit_client/units/unit.dart';

import 'support/avatar.dart';

import 'support/local_account.dart';

void main() {
  testWidgets('the unit IO section can clear and restore all node directions', (
    tester,
  ) async {
    final model = _UnitRepoModel();
    addTearDown(model.dispose);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(url: 'https://example.com', token: 't', active: true),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: UnitPage(uuid: 'u1')),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tapDirection(String label) async {
      final button = find.widgetWithText(TextButton, label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    final topic = find.text('sensors/temperature');
    expect(topic, findsNothing);
    await tapDirection('Входы и выходы');
    expect(topic, findsOneWidget);
    await tapDirection('Входы');
    final calls = model.ioFilters.length;
    await tapDirection('Выходы');
    expect(topic, findsNothing);
    expect(model.ioFilters, hasLength(calls));
    await tapDirection('Выходы');
    expect(topic, findsOneWidget);
    expect(model.ioFilters.last, ['Output']);
  });

  testWidgets('a direct unit page lets only its creator replace the avatar', (
    tester,
  ) async {
    final (original, replacement, small) = (await tester.runAsync(
      () async => (
        await _png(Colors.blue),
        await _png(Colors.green),
        await _png(Colors.red, height: 191),
      ),
    ))!;
    const origin = 'https://instance.example';
    const root = '/api/v1';
    var uploaded = false;
    http.Response json(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );
    final files = MemoryKeyFilePort()..nextPick = small;
    final model = AppModel(
      store: MemoryVaultStore(),
      files: files,
      iconDisk: () async => null,
      client: MockClient((request) async {
        switch ((request.method, request.url.path)) {
          case ('GET', '$root/units/u1'):
            return json({
              'uuid': 'u1',
              'creator_uuid': 'me',
              'icon_uuid': uploaded ? 'new-icon' : 'old-icon',
              'visibility_level': 'Public',
            });
          case ('GET', '$root/units/u2'):
            return json({
              'uuid': 'u2',
              'creator_uuid': 'someone-else',
              'icon_uuid': 'old-icon',
              'visibility_level': 'Public',
            });
          case ('GET', '$root/icons/old-icon'):
            return http.Response.bytes(
              original,
              200,
              headers: {'content-type': 'image/png'},
            );
          case ('GET', '$root/unit-io'):
            return json({'count': 0, 'unit_ios': []});
          case ('POST', '$root/icons'):
            expect(uploaded, isFalse);
            expect(request.headers['x-auth-token'], 'token');
            final body = latin1.decode(request.bodyBytes);
            expect(body, contains('name="entity_type"\r\n\r\nUnit'));
            expect(body, contains('name="entity_uuid"\r\n\r\nu1'));
            expect(body, contains(latin1.decode(replacement)));
            uploaded = true;
            return json({'uuid': 'new-icon'}, status: 201);
          default:
            fail('Unexpected ${request.method} ${request.url.path}');
        }
      }),
    );
    addTearDown(model.dispose);
    useLocalAccount(model.vault);
    model.vault.instances.add(
      InstanceRecord(
        url: '$origin$instancePath',
        token: 'token',
        userUuid: 'me',
        role: 'Owner',
        active: true,
      ),
    );
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/units/u1';
    addTearDown(platform.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    final editor = find.byType(UnitAvatar);
    final picker = find.descendant(
      of: editor,
      matching: find.byKey(const ValueKey('avatar')),
    );
    final photo = find.descendant(of: editor, matching: find.byType(Image));
    Uint8List shownBytes() =>
        (tester.widget<Image>(photo).image as MemoryImage).bytes;
    expect(tester.widget<UnitAvatar>(editor).unit.iconUuid, 'old-icon');
    expect(tester.getSize(picker), const Size.square(192));
    final formats = find.textContaining('PNG, JPEG или WebP от 192');
    expect(formats, findsOneWidget);
    expect(shownBytes(), original);

    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.textContaining('высотой от 192'), findsOneWidget);
    expect(avatarCropFrame, findsNothing);
    expect(uploaded, isFalse);
    expect(shownBytes(), original);

    files.nextPick = base64Decode(widePngAvatar);
    await tester.tap(picker);
    await waitForAvatarCrop(tester);
    expect(uploaded, isFalse);
    await tester.tap(avatarCropCancel);
    await tester.pumpAndSettle();
    expect(avatarCropFrame, findsNothing);
    expect(uploaded, isFalse);
    expect(shownBytes(), original);

    files.nextPick = replacement;
    await tester.tap(picker);
    await waitForAvatar(tester, () => uploaded);
    expect(avatarCropFrame, findsNothing);
    expect(uploaded, isTrue);
    expect(tester.widget<UnitAvatar>(editor).unit.iconUuid, 'new-icon');
    expect(shownBytes(), replacement);

    GoRouter.of(tester.element(editor)).go('/units/u2');
    await tester.pumpAndSettle();
    expect(tester.widget<UnitAvatar>(editor).editable, isFalse);
    expect(picker, findsNothing);
    expect(formats, findsNothing);
    expect(shownBytes(), original);
    expect(tester.takeException(), isNull);
  });

  testWidgets('repo has its own card and ignores a stale repo response', (
    tester,
  ) async {
    final model = _UnitRepoModel();
    await model.load();
    model.vault.instances.add(
      InstanceRecord(url: 'https://example.com', token: 't', active: true),
    );

    Future<void> open(String uuid) async {
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(home: UnitPage(uuid: uuid)),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open('u1');
    expect(find.text('sensors/temperature'), findsNothing);
    expect(find.textContaining('6д 21ч'), findsOneWidget);
    expect(find.text('Репозиторий'), findsOneWidget);
    await open('u2');
    const url = 'https://gitlab.com/pepe/units/long_repository_name.git';
    model.repos['r-u2']!.complete(
      RegistryRepo.fromJson({
        'uuid': 'r-u2',
        'repository_url': url,
        'is_public_repository': true,
        'child_unit_count': 3,
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('long_repository_name'), findsOneWidget);
    expect(find.text(pieceCount('ru', 3)), findsOneWidget);
    expect(find.text(repoAccessLabel('ru', true)), findsWidgets);
    expect(find.textContaining('6д 21ч'), findsOneWidget);

    model.repos['r-u1']!.complete(
      RegistryRepo.fromJson({
        'uuid': 'r-u1',
        'repository_url': 'https://gitlab.com/old/repo.git',
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('long_repository_name'), findsOneWidget);

    await open('u3');
    expect(find.text('Репозиторий'), findsOneWidget);
    model.repos['r-u3']!.completeError(StateError('Repository unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Репозиторий'), findsOneWidget);
    expect(find.textContaining('6д 21ч'), findsOneWidget);
    expect(find.bySemanticsLabel('Ошибка'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final available in [true, false]) {
    testWidgets('the linked repository opens, available=$available', (
      tester,
    ) async {
      final model = _UnitRepoModel();
      await model.load();
      model.vault.instances.add(
        InstanceRecord(
          url: 'https://example.com',
          token: 't',
          userUuid: 'me',
          active: true,
        ),
      );
      final router = GoRouter(
        initialLocation: '/units/u1',
        routes: [
          GoRoute(
            path: '/units/:uuid',
            builder: (_, state) =>
                UnitPage(uuid: state.pathParameters['uuid']!),
          ),
          GoRoute(
            path: '/registry/repo/:uuid',
            builder: (_, state) => Scaffold(
              body: Text('Parent repo ${state.pathParameters['uuid']}'),
            ),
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
      if (available) {
        model.repos['r-u1']!.complete(
          RegistryRepo.fromJson({
            'uuid': 'r-u1',
            'repository_url': 'https://example.com/parent.git',
          }),
        );
      } else {
        model.repos['r-u1']!.completeError(
          StateError('Repository unavailable'),
        );
      }
      await tester.pumpAndSettle();
      final repo = find.text(available ? 'parent' : 'Репозиторий');
      await tester.ensureVisible(repo);
      await tester.tap(repo);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/registry/repo/r-u1');
      expect(find.text('Parent repo r-u1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<Uint8List> _png(Color color, {int height = 192}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(color, BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(192, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

class _UnitRepoModel extends AppModel {
  _UnitRepoModel() : super(store: MemoryVaultStore());

  final repos = <String, Completer<RegistryRepo>>{};
  final ioFilters = <List<String>?>[];

  @override
  Future<Unit> readUnit(String uuid) async => Unit.fromJson({
    'uuid': uuid,
    'repo_uuid': 'r-$uuid',
    'creator_uuid': 'me',
    'visibility_level': 'Public',
    'unit_state': {
      'pu_tag_version': 'v1',
      'time': {'uptime': 595925249},
    },
  });

  @override
  Future<RegistryRepo> readRepo(String uuid) =>
      (repos[uuid] = Completer<RegistryRepo>()).future;

  @override
  Future<({int count, List<UnitIo> ios})> listIos({
    required int offset,
    required int limit,
    String? unitUuid,
    List<String>? types,
  }) async {
    ioFilters.add(types);
    if (types != null && !types.contains('Output')) {
      return (count: 0, ios: const <UnitIo>[]);
    }
    return (
      count: 1,
      ios: [
        UnitIo.fromJson({
          'uuid': 'temp',
          'unit_uuid': unitUuid,
          'topic_name': 'sensors/temperature',
          'type': 'Output',
          'visibility_level': 'Public',
        }),
      ],
    );
  }
}
