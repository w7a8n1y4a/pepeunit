import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/federation/federation_directory.dart';
import 'package:pepeunit_client/features/federation/peer_page.dart';
import 'package:pepeunit_client/features/federation/peer_search.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/federation/directory.dart';
import 'package:pepeunit_client/instances/portrait.dart';

import 'federation_fixture.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Widget _directory(FederationFixture fixture) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: NetworkSearchPage(scope: 3)),
      ),
      GoRoute(
        path: '/peers/view/:uuid',
        builder: (_, state) =>
            Scaffold(body: PeerPage(uuid: state.pathParameters['uuid']!)),
      ),
    ],
  );
  addTearDown(router.dispose);
  return AppScope(
    model: fixture.model,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets(
    'a cached directory shows trusted totals, filters locally, and follows a Local gateway',
    (tester) async {
      final fixture = FederationFixture();
      final model = fixture.model;
      final unlisted = 'ff' * 32;
      model.federationSummary = FederationSummary.fromJson({
        'instance_key_hash': localKey,
        'enabled': true,
        'total_count': 17,
        'trust_count': 2,
        'blocked_count': 2,
        'user_count': 321,
        'unit_count': 40,
        'repo_count': 4,
        'unit_io_count': 180,
        'internal_link_count': 19,
        'external_link_count': 7,
      });
      model.federationPeers = [
        trustedPeer,
        PeerHead(
          uuid: 'local',
          url: '',
          trust: 'Trust',
          keyHash: 'ab' * 32,
          relays: [remoteKey, unlisted],
          connected: true,
          lastPing: 5.25,
          collectionStatus: 'Success',
          lastSuccessDatetime: '2026-04-04T00:00:00Z',
          portrait: const InstancePortrait(
            url: '',
            version: '1.7.0',
            name: 'Lab',
            email: 'lab@example.org',
            telegramContact: '@lab',
            externalLinks: 3,
            internalLinks: 8,
          ),
        ),
        const PeerHead(
          uuid: 'blocked',
          url: 'https://blocked.example',
          trust: 'Blocked',
        ),
        for (var i = 0; i < 13; i++)
          PeerHead(
            uuid: 'new-$i',
            url: 'https://site-$i.example',
            trust: 'New',
          ),
      ];
      fixture.replies['GET /instance/dashboard/public/versions'] = (_) => {
        'version_history': null,
      };
      for (final id in [peerId, 'local']) {
        fixture.replies['POST /peers/$id/search-units'] = (_) => {
          'count': 0,
          'units': [],
        };
      }
      await tester.pumpWidget(_directory(fixture));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Search settings'), findsNothing);
      for (final (tile, value) in [
        ('users', '321'),
        ('units', '40'),
        ('repos', '4'),
        ('topics', '180'),
        ('internal', '19'),
        ('external', '7'),
      ]) {
        expect(
          find.descendant(
            of: _key('federation-stat-$tile'),
            matching: find.text(value),
          ),
          findsOneWidget,
        );
      }
      expect(find.textContaining('Blocked'), findsNothing);
      await tester.click(find.byTooltip('Next'));
      expect(_key('peer:local'), findsNothing);
      await tester.click(find.byIcon(Icons.tune));
      await tester.click(find.widgetWithText(CatalogButton, 'Trusted'));
      expect(_key('peer:local'), findsOneWidget);
      expect(_key('peer:new-1'), findsNothing);
      await tester.enterText(_key('network-search'), 'LAB ababab');
      await tester.pumpAndSettle();
      expect(_key('peer:$peerId'), findsNothing);
      expect(fixture.routes, ['GET /instance/dashboard/public/versions']);
      await tester.click(_key('peer:local'));
      expect(find.textContaining('lab@example.org'), findsOneWidget);
      expect(find.text(shortFingerprint(unlisted)), findsOneWidget);
      expect(find.text('Gateways'), findsOneWidget);
      expect(find.text('Poll'), findsNothing);
      await tester.click(find.text('other.example'));
      expect(find.text('Open by address'), findsOneWidget);
      expect(fixture.routes.last, 'POST /peers/$peerId/search-units');
    },
  );

  testWidgets(
    'moderation can show blocked rows and a disabled federation hides remote searches',
    (tester) async {
      final fixture = FederationFixture(role: 'Admin', enabled: false);
      const peer = PeerHead(
        uuid: 'bad',
        url: 'https://unavailable.example',
        trust: 'Blocked',
        blockReason: 'AbnormalTraffic',
      );
      fixture.model.federationPeers = [trustedPeer, peer];
      await tester.pumpWidget(
        fixture.screen(
          SingleChildScrollView(
            child: Column(
              children: [
                FederationStatisticsStrip(
                  FederationSummary.fromJson({
                    'blocked_count': 1,
                    'enabled': false,
                  }),
                ),
                const FederationDirectory(moderation: true),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Blocked · 1'), findsOneWidget);
      expect(find.textContaining('Federation is disabled'), findsOneWidget);
      await tester.click(find.byIcon(Icons.tune));
      await tester.click(find.widgetWithText(CatalogButton, 'Blocked'));
      expect(_key('peer:bad'), findsOneWidget);
      expect(_key('peer:$peerId'), findsNothing);
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: 'bad')));
      await tester.pumpAndSettle();
      expect(find.text('Abnormal traffic'), findsOneWidget);
      expect(_key('peer-action:delete'), findsNothing);
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
      await tester.pumpAndSettle();
      expect(find.byType(PeerSearch), findsNothing);
      expect(_key('peer-action:scan'), findsNothing);
      fixture.model.target!.role = 'User';
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: 'bad')));
      await tester.pumpAndSettle();
      expect(find.text('Instance not found.'), findsOneWidget);
      expect(find.text('Abnormal traffic'), findsNothing);
      expect(fixture.requests, isEmpty);
    },
  );

  testWidgets(
    'blocking needs a reason and a failed poll leaves the owner in control',
    (tester) async {
      final fixture = FederationFixture(role: 'Owner')..stubRefresh();
      fixture.model.federationPeers = [
        PeerHead(
          uuid: peerId,
          url: trustedPeer.url,
          trust: 'Pending',
          keyHash: remoteKey,
        ),
      ];
      fixture.replies['POST /peers/$peerId/scan'] = (_) =>
          http.Response('', 503);
      fixture.replies['PATCH /peers/$peerId'] = (_) => {};
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
      await tester.pumpAndSettle();
      await tester.click(_key('peer-action:scan'));
      expect(find.byType(CatalogError), findsOneWidget);
      await tester.click(_key('peer-action:Blocked'));
      final confirm = find.widgetWithText(CatalogButton, 'Confirm');
      expect(tester.widget<CatalogButton>(confirm).onPressed, isNull);
      await tester.click(find.text('Block reason'));
      await tester.click(find.text('Excessive load'));
      await tester.click(confirm);
      expect(fixture.requests.singleWhere((r) => r.method == 'PATCH').json, {
        'trust_status': 'Blocked',
        'block_reason': 'ExcessiveLoad',
      });
    },
  );

  testWidgets(
    'confirming a fingerprint after a session change does not change trust',
    (tester) async {
      final fixture = FederationFixture(role: 'Owner');
      fixture.model.federationPeers = [
        PeerHead(
          uuid: peerId,
          url: trustedPeer.url,
          trust: 'Pending',
          keyHash: remoteKey,
        ),
      ];
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
      await tester.pumpAndSettle();
      await tester.click(_key('peer-action:Trust'));
      await tester.enterText(
        _key('verify-fingerprint'),
        ' ${remoteKey.toUpperCase()} ',
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CatalogButton>(
              find.widgetWithText(CatalogButton, 'Confirm'),
            )
            .onPressed,
        isNotNull,
      );
      fixture.model.target!.token = 'changed';
      await tester.click(find.text('Confirm'));
      expect(_key('verify-fingerprint'), findsNothing);
      expect(fixture.requests, isEmpty);
    },
  );

  testWidgets(
    'a cancelled removal is harmless, confirmation removes only the chosen peer',
    (tester) async {
      final fixture = FederationFixture(role: 'Owner')..stubRefresh();
      fixture.model.federationPeers = [
        const PeerHead(
          uuid: peerId,
          url: 'https://remove.example',
          trust: 'New',
        ),
      ];
      fixture.replies['GET /instance/dashboard/public/versions'] = (_) => {};
      fixture.replies['DELETE /peers/$peerId'] = (_) => null;
      await tester.pumpWidget(_directory(fixture));
      await tester.pumpAndSettle();
      await tester.click(_key('peer:$peerId'));
      await tester.click(_key('peer-action:delete'));
      await tester.click(find.text('Cancel'));
      expect(fixture.routes.where((r) => r.startsWith('DELETE')), isEmpty);
      await tester.click(_key('peer-action:delete'));
      await tester.click(find.text('Confirm'));
      expect(fixture.routes.where((r) => r.startsWith('DELETE')), [
        'DELETE /peers/$peerId',
      ]);
      expect(find.byType(FederationDirectory), findsOneWidget);
      expect(_key('peer:$peerId'), findsNothing);
    },
  );

  testWidgets(
    'short pages advance by rows returned and a late page cannot replace a newer search',
    (tester) async {
      final fixture = FederationFixture();
      final slow = Completer<Object?>();
      fixture.replies['POST /peers/$peerId/search-units'] = (r) {
        final body = r.json;
        if (body['search_string'] == 'slow') return slow.future;
        final start = body['offset'] as int;
        return {
          'count': 3,
          'units': [
            for (int i = start; i < 3 && i < start + 2; i++)
              {'uuid': 'row-$i', 'name': 'Unit $i'},
          ],
        };
      };
      await tester.pumpWidget(
        fixture.screen(
          SingleChildScrollView(
            child: PeerSearch(
              peer: trustedPeer,
              onInput: (_) => fail('Unexpected input'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.click(find.byTooltip('Next'));
      expect(_key('peer-unit:row-2'), findsOneWidget);
      await tester.click(find.byTooltip('Previous'));
      expect(fixture.requests.map((r) => r.json['offset']), [0, 2, 0]);
      await tester.enterText(_key('peer-query'), 'slow');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.enterText(_key('peer-query'), inputIo);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      slow.complete({
        'count': 1,
        'units': [
          {'uuid': inputUnit, 'name': 'Stale result'},
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('Stale result'), findsNothing);
      expect(find.text('Unit 0'), findsOneWidget);
      await tester.click(find.byIcon(Icons.tune));
      await tester.click(find.text('By topic UUID'));
      await tester.enterText(
        _key('peer-repository'),
        ' https://forge.example/team/relay.git ',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(fixture.requests.last.json, {
        'unit_io_uuids': [inputIo],
        'repository_url': 'https://forge.example/team/relay.git',
        'offset': 0,
        'limit': 10,
      });
    },
  );

  testWidgets(
    'mismatched ownership hides the input, retry handles an empty topic list',
    (tester) async {
      final fixture = FederationFixture();
      fixture.replies['POST /peers/$peerId/search-users'] = (_) => {
        'count': 1,
        'users': [
          {
            'uuid': proposalId,
            'login': 'Alex',
            'hash_public_key': source.owner,
          },
        ],
      };
      fixture.replies['POST /peers/$peerId/search-units'] = (_) => {
        'count': 1,
        'units': [
          {'uuid': inputUnit, 'name': 'Lamp'},
        ],
      };
      final list = 'POST /peers/$peerId/list-unit-io';
      fixture.replies[list] = (_) => {
        'owner_key_hash': destination.owner,
        'unit_ios': [
          {'uuid': inputIo, 'name': 'power', 'type': 'Input'},
        ],
      };
      await tester.pumpWidget(
        fixture.screen(
          SingleChildScrollView(
            child: PeerSearch(
              peer: trustedPeer,
              onInput: (_) => fail('Wrong owner'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.click(find.text('Users'));
      await tester.click(_key('peer-user:$proposalId'));
      await tester.click(_key('peer-unit:$inputUnit'));
      expect(
        find.textContaining('does not match the selected user'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.link), findsNothing);
      fixture.replies[list] = (_) => {'unit_ios': []};
      await tester.click(find.text('Retry'));
      expect(find.text('No available topics.'), findsOneWidget);
      await tester.click(find.text('Lamp'));
      expect(fixture.requests.last.json['creator_uuid'], proposalId);
      await tester.click(find.text('Alex'));
      expect(fixture.requests.last.json.containsKey('creator_uuid'), isFalse);
    },
  );
}
