import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/network/instance_peers_page.dart';
import 'package:pepeunit_client/features/network/network_row_avatar.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/main.dart';

import 'support/local_account.dart';

const _pending = 'https://pending.example$instancePath';
const _blocked = 'https://blocked.example$instancePath';
const _tracked = 'https://tracked.example$instancePath';

void main() {
  testWidgets('favorite instance moderation is separate from public Network', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/peers/search';
    addTearDown(platform.clearDefaultRouteNameTestValue);

    final instance = InstanceRecord(
      url: devInstanceUrl,
      token: 'instance-token',
      userUuid: 'staff-user',
      role: 'Owner',
      active: true,
    );
    final store = MemoryVaultStore()..vault = Vault(instances: [instance]);
    useLocalAccount(store.vault);
    store.vault.instances.add(
      InstanceRecord(url: _tracked, token: 'peer-token', userUuid: 'peer-user'),
    );
    final peers = {
      devInstanceUrl: 'Trust',
      _pending: 'Pending',
      _blocked: 'Blocking',
    };
    var moderationReads = 0;
    var selfPolls = 0;
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGNgAAIAAAUAAQ'
      'ottjwAAAAASUVORK5CYII=',
    );
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/peers' && request.method == 'GET') {
        if (request.headers['x-auth-token'] != 'instance-token') {
          return http.Response('{}', 503);
        }
        moderationReads++;
      }
      final body = switch ((request.method, request.url.path)) {
        ('GET', '/api/v1/users/staff-user') => {
          'uuid': 'staff-user',
          'role': 'Owner',
        },
        ('GET', instancePath) => {
          'version': '1.6.0',
          if (request.url.host == 'tracked.example') 'icon_uuid': 'peer-icon',
        },
        ('GET', '/api/v1/peers/addresses') => {
          'total_count': peers.length,
          'urls': peers.keys.toList(),
        },
        ('GET', '/api/v1/peers') => {
          'total_count': peers.length,
          'peers': [
            for (final peer in peers.entries)
              {
                'uuid': switch (peer.key) {
                  devInstanceUrl => 'self-id',
                  _pending => 'pending-id',
                  _blocked => 'blocked-id',
                  _ => 'tracked-id',
                },
                'url': peer.key,
                'trust_status': peer.value,
              },
          ],
        },
        _ => <String, Object?>{},
      };
      if (request.url.toString() == _pending) return http.Response('', 503);
      if (request.url.path == '/api/v1/icons/peer-icon') {
        expect(request.headers['x-auth-token'], 'peer-token');
        return http.Response.bytes(png, 200);
      }
      if (request.method == 'POST') {
        expect(request.headers['x-auth-token'], 'instance-token');
        if (request.url.path == '/api/v1/peers/self-id/scan') {
          expect(request.url.host, Uri.parse(devInstanceUrl).host);
          selfPolls++;
          return http.Response('', 204);
        }
        expect(request.url.path, '/api/v1/peers');
        expect(jsonDecode(request.body), {'url': _tracked});
        peers[_tracked] = 'Trust';
        return http.Response('{}', 201);
      }
      if (request.method == 'PATCH') {
        expect(request.url.path, '/api/v1/peers/pending-id');
        expect(request.headers['x-auth-token'], 'instance-token');
        final patch = jsonDecode(request.body) as Map<String, Object?>;
        peers[_pending] = patch['trust_status']! as String;
      }
      return http.Response(jsonEncode(body), 200);
    });
    final model = AppModel(
      store: store,
      client: client,
      hostedUrl: () async => null,
      iconDisk: () async => null,
    );
    await model.load();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    final add = find.widgetWithText(CatalogButton, 'Добавить инстанс');
    final moderation = find.byType(InstancePeersPage);
    final moderationButton = find.byKey(
      const ValueKey('instance-section-moderation'),
    );
    final self = find.byKey(const ValueKey('open:$devInstanceUrl'));
    final pending = find.byKey(const ValueKey('open:$_pending'));
    final blocked = find.byKey(const ValueKey('open:$_blocked'));
    final tracked = find.byKey(const ValueKey('open:$_tracked'));
    final router = GoRouter.of(tester.element(find.byType(NetworkSearchPage)));
    expect(add, findsOneWidget);
    expect(moderationButton, findsNothing);
    expect(find.text('Отслеживать инстанс'), findsNothing);
    expect(self, findsOneWidget);
    expect(pending, findsOneWidget);
    expect(moderationReads, 0);

    await tester.tap(find.widgetWithText(CatalogButton, 'Модерация'));
    await tester.pumpAndSettle();
    expect(router.state.uri.queryParameters['section'], 'moderation');
    expect(moderation, findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('shell-instance')));
    await tester.pumpAndSettle();
    final instanceLocation = router.state.uri;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(find.byKey(const ValueKey('instance-site'))),
        scrollDelta: const Offset(0, 240),
      ),
    );
    await tester.pumpAndSettle();
    expect(moderationButton.hitTestable(), findsOneWidget);
    await tester.tap(moderationButton);
    await tester.pumpAndSettle();
    expect(router.state.uri, instanceLocation);
    expect(moderation, findsOneWidget);
    expect(moderationReads, greaterThan(0));
    expect(pending, findsOneWidget);
    expect(blocked, findsOneWidget);
    WorkspaceStatusText status(Finder card) =>
        tester.widget<WorkspaceStatusText>(
          find.descendant(of: card, matching: find.byType(WorkspaceStatusText)),
        );
    expect(status(self).label, 'Доверенный');
    expect(status(self).tone, WorkspaceStatusTone.success);
    expect(status(pending).tone, WorkspaceStatusTone.pending);
    expect(status(blocked).tone, WorkspaceStatusTone.error);

    await tester.tap(find.widgetWithText(CatalogButton, 'Доверенный'));
    await tester.pumpAndSettle();
    expect(self, findsOneWidget);
    expect(pending, findsNothing);
    await tester.tap(self);
    await tester.pumpAndSettle();
    expect(moderation, findsNothing);
    expect(
      find.byKey(const ValueKey('instance-section-peer-moderation')),
      findsOneWidget,
    );
    expect(find.text('Блокировать'), findsOneWidget);
    expect(find.text('Удалить'), findsOneWidget);
    await tester.tap(find.text('Опрос'));
    await tester.pumpAndSettle();
    expect(selfPolls, 1);
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CatalogButton, 'Все'));
    await tester.pumpAndSettle();

    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'https://tracked.example');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Подтвердить'));
    await tester.pumpAndSettle();
    expect(moderation, findsOneWidget);
    expect(tracked, findsOneWidget);
    expect(status(tracked).tone, WorkspaceStatusTone.success);
    final avatar = tester.widget<NetworkRowAvatar>(
      find.descendant(of: tracked, matching: find.byType(NetworkRowAvatar)),
    );
    expect(avatar.image, png);
    expect(avatar.size, 48);
    expect(model.vault.pinned, isEmpty);
    final search = find.byKey(const ValueKey('instance-peers-search'));
    await tester.enterText(search, 'tracked');
    await tester.pumpAndSettle();
    expect(tracked, findsOneWidget);
    expect(self, findsNothing);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();

    model.target!.role = 'Admin';
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(add, findsNothing);
    expect(pending, findsOneWidget);
    final waitingFilter = find.widgetWithText(CatalogButton, 'Ожидает');
    await tester.tap(waitingFilter);
    await tester.pumpAndSettle();
    expect(pending, findsOneWidget);
    expect(self, findsNothing);
    expect(tracked, findsNothing);
    expect(blocked, findsNothing);
    await tester.tap(pending);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Доверять'));
    await tester.pumpAndSettle();
    expect(peers[_pending], 'Trust');
    await tester.tap(find.text('Блокировать'));
    await tester.pumpAndSettle();
    expect(peers[_pending], 'Blocking');

    router.pop();
    await tester.pumpAndSettle();
    expect(pending, findsNothing);
    await tester.tap(find.widgetWithText(CatalogButton, 'Заблокирован'));
    await tester.pumpAndSettle();
    expect(pending, findsOneWidget);

    model.toggleTrust('Blocking');
    model.target!.role = 'User';
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(moderation, findsNothing);
    expect(moderationButton, findsNothing);
    router.go('/peers/search');
    await tester.pumpAndSettle();
    expect(add, findsOneWidget);
    expect(find.text('Настройки поиска'), findsNothing);
    expect(blocked, findsNothing);
    await tester.tap(find.text('Фильтры'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CatalogButton, 'Заблокирован'), findsNothing);
    expect(blocked, findsNothing);
    expect(pending, findsNothing);
    expect(model.visibleInstances(searched: false), isNot(contains(_blocked)));
  });
}
