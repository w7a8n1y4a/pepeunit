import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/account/profile_preferences.dart';
import 'package:pepeunit_client/features/federation/federation_directory.dart';
import 'package:pepeunit_client/features/federation/links_page.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/instance_sections.dart';
import 'package:pepeunit_client/features/network/network_add_page.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/units/unit_pipe_pages.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/main.dart';

import 'federation_fixture.dart';
import 'support/local_account.dart';

Finder _key(String id) => find.byKey(ValueKey(id));

class _TelegramModel extends AppModel {
  _TelegramModel() : super(store: MemoryVaultStore());

  final pending = Completer<String>();
  final opened = <Uri>[];

  @override
  Future<String> verificationLink(String url) => pending.future;

  @override
  Future<void> openExternal(Uri uri) async => opened.add(uri);

  @override
  bool canReadInstanceOverview(String url) => false;
}

extension on FederationFixture {
  Future<void> flags(
    WidgetTester tester, {
    bool? dataPipe,
    bool? telegram,
    bool? federation,
  }) async {
    model.portraits[devInstanceUrl] = model.portraits[devInstanceUrl]!.copyWith(
      datapipe: dataPipe,
      telegram: telegram,
      federation: federation,
    );
    model.notifyListeners();
    await tester.pumpAndSettle();
  }

  Future<GoRouter> workspace(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1420, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    useLocalAccount(model.vault);
    replies['GET /instance/dashboard/public/versions'] = (_) => {};
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();
    return GoRouter.of(tester.element(find.byType(NetworkSearchPage)));
  }
}

void main() {
  testWidgets(
    'feature changes hide preferences without changing their values',
    (tester) async {
      final fixture = FederationFixture();
      final saved = fixture.model.vault.alerts;
      await tester.pumpWidget(fixture.screen(const ProfileNotifications()));
      await fixture.flags(tester, dataPipe: true, telegram: true);
      expect(find.text('DataPipe'), findsOneWidget);
      expect(find.text('Send a copy to Telegram'), findsOneWidget);
      await fixture.flags(tester, dataPipe: false, telegram: false);
      expect(find.text('DataPipe'), findsNothing);
      expect(find.text('Send a copy to Telegram'), findsNothing);
      expect(find.text('Daily summaries'), findsOneWidget);
      await fixture.flags(tester, dataPipe: true);
      expect(find.text('DataPipe'), findsOneWidget);
      expect(find.text('Send a copy to Telegram'), findsNothing);
      expect(fixture.model.vault.alerts, same(saved));
      expect(fixture.requests, isEmpty);
    },
  );

  testWidgets('a pending Telegram link cannot open after the bot is disabled', (
    tester,
  ) async {
    final model = _TelegramModel();
    addTearDown(model.dispose);
    useLocalAccount(model.vault);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        active: true,
        token: 'session',
        userUuid: 'account',
      ),
    );
    const portrait = InstancePortrait(url: devInstanceUrl, telegram: true);
    model.portraits[devInstanceUrl] = portrait;
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: InstancePage(url: devInstanceUrl)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_key('instance-telegram'));
    await tester.pump();
    expect(
      tester.widget<CatalogButton>(_key('instance-telegram')).busy,
      isTrue,
    );
    model.portraits[devInstanceUrl] = portrait.copyWith(telegram: false);
    model.notifyListeners();
    model.pending.complete('https://bot.example/verify');
    await tester.pumpAndSettle();
    expect(_key('instance-telegram'), findsNothing);
    expect(model.opened, isEmpty);
  });

  testWidgets(
    'turning off DataPipe closes a pushed data page and blocks deep links',
    (tester) async {
      final fixture = FederationFixture();
      final router = await fixture.workspace(tester);
      fixture.replies['GET /data-pipes/$inputIo/samples'] = (_) => {
        'count': 0,
        'pipe_data': [],
      };
      const data = '/units/pipe/$inputIo/data';
      const pipe = '/units/$inputUnit/io/$inputIo/pipe';
      unawaited(router.push(data));
      await tester.pumpAndSettle();
      expect(find.byType(UnitPipeDataPage), findsOneWidget);
      await fixture.flags(tester, dataPipe: false);
      expect(find.byType(UnitPipeDataPage, skipOffstage: false), findsNothing);
      for (final path in [data, pipe, '$pipe/editor', '/dashboards/new']) {
        router.go(path);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/peers/search');
      }
      expect(
        fixture.routes.where((r) => r.contains('/data-pipes/')),
        hasLength(1),
      );
      await fixture.flags(tester, dataPipe: true);
      router.go(data);
      await tester.pumpAndSettle();
      expect(find.byType(UnitPipeDataPage), findsOneWidget);
    },
  );

  testWidgets('federation can close while the owner is viewing a peer', (
    tester,
  ) async {
    final fixture = FederationFixture(role: 'Owner');
    final model = fixture.model;
    const pinned = 'https://saved.example/api/v1/instance';
    const previous = 'https://previous.example/api/v1/instance';
    final remote = canonicalInstanceUrl(trustedPeer.url);
    model.vault.pinned.add(pinned);
    model.vault.instances.add(InstanceRecord(url: previous, token: 'previous'));
    model.discovered.add(remote);
    final router = await fixture.workspace(tester);
    expect(find.byType(FederationDirectory), findsOneWidget);
    expect(model.canTrackPeer, isTrue);
    unawaited(router.push('/peers/view/$peerId'));
    await tester.pumpAndSettle();
    expect(_key('peer-portrait'), findsOneWidget);
    await fixture.flags(tester, federation: false);
    expect(_key('peer-portrait'), findsNothing);
    expect(find.byType(FederationDirectory), findsNothing);
    expect(find.text('Moderation'), findsNothing);
    expect(_key('open:$pinned'), findsOneWidget);
    expect(_key('open:$previous'), findsOneWidget);
    expect(_key('open:$remote'), findsNothing);
    expect(model.canTrackPeer, isFalse);
    expect(model.federationApiAvailable, isTrue);
    for (final path in ['/peers/view/$peerId', '/peers/track']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/peers/search');
    }
    router.go('/peers/add');
    await tester.pumpAndSettle();
    expect(
      tester.widget<NetworkAddPage>(find.byType(NetworkAddPage)).track,
      isFalse,
    );
    router.go('/peers/search');
    await fixture.flags(tester, federation: true);
    expect(find.byType(FederationDirectory), findsOneWidget);
    expect(model.canTrackPeer, isTrue);
  });

  test('owners can still configure flags while moderation is unavailable', () {
    for (final route in ['moderation', 'peer-moderation', 'instance-flags']) {
      final result = selectInstanceSection(
        route,
        signedIn: true,
        owner: true,
        staff: true,
        canModeratePeer: true,
        federationDisabled: true,
      );
      expect(result.menu, contains(InstanceSection.settings));
      expect(result.menu, isNot(contains(InstanceSection.moderation)));
      expect(result.menu, isNot(contains(InstanceSection.peerModeration)));
      expect(
        result.active,
        route == 'instance-flags'
            ? InstanceSection.settings
            : InstanceSection.overview,
      );
    }
  });

  testWidgets(
    'local links remain available after closing an external link draft',
    (tester) async {
      final fixture = FederationFixture();
      fixture.replies['GET /federation/links'] = (_) => {
        'count': 0,
        'links': [],
      };
      fixture.replies['GET /units'] = (_) => {'count': 0, 'units': []};
      await tester.pumpWidget(fixture.screen(const LinksPage()));
      await tester.pumpAndSettle();
      await tester.click(_key('links-create'));
      await tester.click(find.widgetWithText(CatalogButton, 'External'));
      expect(_key('link-instance-search'), findsOneWidget);
      await fixture.flags(tester, federation: false);
      expect(_key('link-instance-search'), findsNothing);
      await tester.click(_key('links-filters'));
      expect(_key('links-filter-external'), findsNothing);
      expect(_key('links-filter-internal'), findsOneWidget);
      await tester.click(_key('links-create'));
      expect(find.text('External'), findsNothing);
      expect(_key('link-input'), findsOneWidget);
      expect(_key('link-output'), findsOneWidget);
    },
  );

  testWidgets(
    'closed registration keeps sign-in with an existing key available',
    (tester) async {
      final fixture = FederationFixture();
      useLocalAccount(fixture.model.vault);
      const remote = 'https://closed.example/api/v1/instance';
      fixture.model.portraits[remote] = const InstancePortrait(
        url: remote,
        version: '1.7.0',
        registration: false,
      );
      await tester.pumpWidget(fixture.screen(const InstancePage(url: remote)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Registration is closed'), findsOneWidget);
      expect(
        tester.widget<CatalogButton>(_key('instance-favorite')).onPressed,
        isNotNull,
      );
      expect(fixture.requests, isEmpty);
    },
  );
}
