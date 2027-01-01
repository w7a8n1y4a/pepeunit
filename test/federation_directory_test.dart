import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/billing/amounts.dart';
import 'package:pepeunit_client/features/federation/federation_directory.dart';
import 'package:pepeunit_client/features/federation/peer_page.dart';
import 'package:pepeunit_client/features/federation/peer_search.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/network_instances_table.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/network/users_page.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/federation/directory.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/locale/fonts.dart';

import 'federation_fixture.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

PeerHead _peer(String id, String trust, int? users) {
  final url = 'https://$id.example';
  return PeerHead(
    uuid: id,
    url: url,
    trust: trust,
    portrait: InstancePortrait(url: url, users: users),
  );
}

Future<void> _showPeers(WidgetTester tester, FederationFixture fixture) async {
  await tester.binding.setSurfaceSize(const Size(1440, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    fixture.screen(const SingleChildScrollView(child: FederationDirectory())),
  );
  await tester.pumpAndSettle();
}

void _expectOrder(WidgetTester tester, List<String> rows) {
  final positions = [for (final id in rows) tester.getTopLeft(_key(id)).dy];
  expect(positions, orderedEquals([...positions]..sort()));
}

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
      GoRoute(
        path: '/peers/instance',
        builder: (_, state) => Scaffold(
          body: InstancePage(url: state.uri.queryParameters['url']!),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  return AppScope(
    model: fixture.model,
    child: MaterialApp.router(routerConfig: router),
  );
}

Future<void> _loadFont() async {
  final font = FontLoader('OpenGost Type B')
    ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
  await font.load();
}

void main() {
  for (final (language, messages, storage, bonus) in [
    ('ru', '3 600 сообщений', '1 ГБ за час', 'Бонус в день'),
    ('en', '3,600 messages', '1 GB for 1 hour', 'Daily bonus'),
  ]) {
    testWidgets(
      'compact prices retain precise sorting and ETH tooltips in $language',
      (tester) async {
        await _loadFont();
        final fixture = FederationFixture();
        PeerHead paid(
          String id,
          String messages,
          String storage,
          String? bonus,
        ) {
          final url = 'https://$id.example';
          return PeerHead(
            uuid: id,
            url: url,
            trust: 'Trust',
            portrait: InstancePortrait(
              url: url,
              billing: true,
              messagePrice: PublishedRate.parse(messages),
              storagePrice: PublishedRate.parse(storage),
              dailyBonus: PublishedRate.parse(bonus),
            ),
          );
        }

        fixture.model.vault.language = language;
        fixture.model.federationPeers = [
          paid('a', '1234567891', '0.0000002', '0'),
          paid('z', '1234567890', '0.0000003', '200000000000'),
          paid('old', '2000000000', '12000000000', null),
        ];
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        await tester.pumpWidget(
          AppScope(
            model: fixture.model,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'OpenGost Type B'),
              home: const Scaffold(
                body: SingleChildScrollView(child: FederationDirectory()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.click(_key('network-column:messages'));
        _expectOrder(tester, ['peer:z', 'peer:a']);
        for (final width in [1440.0, 1170.0, 920.0, 620.0, 320.0]) {
          await tester.binding.setSurfaceSize(Size(width, 900));
          await tester.pumpAndSettle();
          if (width > 1000) {
            for (final header in [messages, storage, bonus]) {
              final text = tester.renderObject<RenderParagraph>(
                find.text(header),
              );
              expect(text.didExceedMaxLines, isFalse, reason: header);
            }
          } else {
            final ru = language == 'ru';
            final phone = width == 320;
            if (width == 920) {
              expect(_key('network-sort'), findsNothing);
              expect(tester.getSize(_key('peer:z')).height, 44);
              await tester.click(_key('network-column:up'));
              await tester.click(_key('network-column:users'));
              expect(tester.takeException(), isNull);
            } else {
              expect(_key('network-sort'), findsOneWidget);
            }
            if (phone) {
              expect(find.text('200 Gwei'), findsNothing);
              await tester.click(_key('network-rates'));
            } else {
              expect(_key('network-rates'), findsNothing);
            }
            for (final (field, label) in [
              (
                'messages',
                phone
                    ? messages
                    : ru
                    ? '3 600 сообщ.'
                    : '3,600 msgs',
              ),
              (
                'storage',
                phone
                    ? storage
                    : ru
                    ? '1 ГБ·ч'
                    : '1 GB·h',
              ),
              (
                'bonus',
                phone
                    ? bonus
                    : ru
                    ? 'Бонус/день'
                    : 'Daily bonus',
              ),
            ]) {
              final container = phone
                  ? _key('peer:z')
                  : _key('network-column:$field');
              expect(
                find.descendant(of: container, matching: find.text(label)),
                findsOneWidget,
              );
              if (!phone) {
                expect(
                  find.descendant(of: container, matching: find.text('Gwei')),
                  findsOneWidget,
                );
              }
            }
            if (!phone) {
              expect(
                tester.getSize(_key('peer:z')).height,
                lessThanOrEqualTo(56),
              );
            }
            expect(_key('network-horizontal-scrollbar'), findsNothing);
          }
          final suffix = width == 620 || width == 920 ? '' : ' Gwei';
          expect(find.text('≈ 1.2346$suffix'), findsNWidgets(2));
          expect(find.text('2e-16$suffix'), findsOneWidget);
          expect(find.text('200$suffix'), findsOneWidget);
          expect(
            find.descendant(
              of: _key('peer:a'),
              matching: find.text('0$suffix'),
            ),
            findsOneWidget,
          );
          expect(find.byTooltip('0.0000002 ETH'), findsOneWidget);
          expect(find.byTooltip('0.00000000123456789 ETH'), findsOneWidget);
          expect(
            find.byTooltip('0.0000000000000000000000002 ETH'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
        await tester.click(_key('network-rates'));
        expect(find.text('200 Gwei'), findsNothing);
        await tester.click(_key('network-sort'));
        await tester.click(find.widgetWithText(MenuItemButton, bonus));
        expect(find.text('200 Gwei'), findsOneWidget);
        _expectOrder(tester, ['peer:z', 'peer:a', 'peer:old']);
        await tester.click(_key('network-sort-direction'));
        _expectOrder(tester, ['peer:a', 'peer:z', 'peer:old']);
        await fixture.model.setBillingUnit(CurrencyUnit.eth);
        await tester.pumpAndSettle();
        expect(find.text('0.0000002 ETH'), findsOneWidget);
        expect(find.text('2e-25 ETH'), findsOneWidget);
        final amounts = find.text('≈ 0.0000000012346 ETH');
        expect(amounts, findsNWidgets(2));
        for (final text in tester.renderObjectList<RenderParagraph>(amounts)) {
          expect(text.didExceedMaxLines, isFalse);
        }
        await tester.binding.setSurfaceSize(const Size(1440, 900));
        await tester.pumpAndSettle();
        await tester.click(_key('network-column:storage'));
        _expectOrder(tester, ['peer:a', 'peer:z']);
        await tester.click(_key('network-column:bonus'));
        _expectOrder(tester, ['peer:z', 'peer:a', 'peer:old']);
        await tester.click(_key('network-column:bonus'));
        _expectOrder(tester, ['peer:a', 'peer:z', 'peer:old']);
      },
    );
  }

  testWidgets('a single paid peer keeps compact rows and shared counters', (
    tester,
  ) async {
    await _loadFont();
    final fixture = FederationFixture();
    final model = fixture.model;
    model.vault.language = 'ru';
    model.federationPeers = [
      for (final paid in [false, true])
        PeerHead(
          uuid: paid ? 'paid' : 'free',
          url: 'https://$paid.example',
          trust: 'Trust',
          collectionStatus: 'Success',
          portrait: InstancePortrait(
            url: 'https://$paid.example',
            version: '1.8.1',
            users: paid ? 1583 : 234,
            repos: paid ? 42 : 33,
            units: paid ? 88 : 799,
            datapipe: true,
            registration: false,
            telegram: false,
            federation: true,
            billing: paid,
            messagePrice: paid ? PublishedRate.parse('1234567891') : null,
            storagePrice: paid ? PublishedRate.parse('35000000000') : null,
            dailyBonus: paid ? PublishedRate.parse('200000000000') : null,
          ),
        ),
    ];
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          theme: ThemeData(fontFamily: defaultFontFamily),
          builder: (_, child) =>
              ClientFont(family: defaultFontFamily, child: child!),
          home: const Scaffold(
            body: SingleChildScrollView(child: FederationDirectory()),
          ),
        ),
      ),
    );
    final free = _key('peer:free');
    final paid = _key('peer:paid');
    for (final width in [920.0, 650.0, 350.0, 320.0]) {
      await tester.binding.setSurfaceSize(Size(width, 830));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: free, matching: find.text('Бесплатно')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: paid, matching: find.byIcon(Icons.schedule)),
        findsNothing,
      );
      expect(_key('network-horizontal-scrollbar'), findsNothing);
      if (width > 600) {
        final maxHeight = width == 920 ? 44 : 56;
        expect(tester.getSize(free).height, lessThanOrEqualTo(maxHeight));
        expect(tester.getSize(paid).height, lessThanOrEqualTo(maxHeight));
        for (final (counter, first, second) in [
          ('users', '1583', '234'),
          ('repositories', '42', '33'),
          ('units', '88', '799'),
        ]) {
          final column = _key('network-column:$counter');
          expect(column, findsOneWidget);
          for (final value in [first, second]) {
            expect(
              tester.getCenter(find.text(value)).dx,
              closeTo(tester.getCenter(column).dx, 1),
            );
          }
        }
        await tester.click(_key('network-column:repositories'));
        _expectOrder(
          tester,
          width == 920
              ? ['peer:free', 'peer:paid']
              : ['peer:paid', 'peer:free'],
        );
      } else {
        expect(tester.getSize(free).height, lessThanOrEqualTo(106));
        expect(tester.getSize(paid).height, lessThanOrEqualTo(106));
        expect(tester.getSize(free).height, tester.getSize(paid).height);
        for (final column in ['users', 'repositories', 'units']) {
          final icon = _key('network-icon:$column');
          expect(
            tester.getCenter(find.descendant(of: free, matching: icon)).dx,
            tester.getCenter(find.descendant(of: paid, matching: icon)).dx,
          );
        }
        final details = find.descendant(
          of: paid,
          matching: _key('network-details'),
        );
        expect(find.text('35 Gwei'), findsNothing);
        expect(find.text('DataPipe'), findsNothing);
        await tester.click(details);
        expect(find.text('DataPipe'), findsOneWidget);
        expect(find.text('Регистрация'), findsOneWidget);
        expect(find.text('35 Gwei'), findsOneWidget);
        expect(
          find.descendant(of: free, matching: find.text('DataPipe')),
          findsNothing,
        );
        await tester.click(details);
        expect(find.text('DataPipe'), findsNothing);
        expect(find.text('35 Gwei'), findsNothing);
        await tester.click(_key('network-rates'));
        expect(find.text('Бесплатно'), findsOneWidget);
        expect(_key('network-icon:users'), findsNothing);
        expect(
          find.descendant(of: paid, matching: find.text('35 Gwei')),
          findsOneWidget,
        );
        await tester.click(_key('network-rates'));
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('expanded phone details follow the peer after sorting', (
    tester,
  ) async {
    await _loadFont();
    final fixture = FederationFixture();
    const domain = 'a-long-hostname-for-a-remote-instance';
    fixture.model.federationPeers = [
      _peer(domain, 'Trust', 40),
      _peer('other', 'Trust', 10),
    ];
    await _showPeers(tester, fixture);
    await tester.binding.setSurfaceSize(const Size(320, 800));
    await tester.pumpAndSettle();
    final peer = _key('peer:$domain');
    final title = find.descendant(
      of: peer,
      matching: find.text('$domain.example'),
    );
    bool truncated() =>
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines;
    expect(truncated(), isTrue);
    await tester.click(
      find.descendant(of: peer, matching: _key('network-details')),
    );
    expect(truncated(), isFalse);
    await tester.click(_key('network-sort-direction'));
    expect(truncated(), isFalse);
    expect(
      find.descendant(of: peer, matching: find.text('Availability')),
      findsOneWidget,
    );
    expect(find.text('Availability'), findsOneWidget);
    expect(_key('network-horizontal-scrollbar'), findsNothing);
    expect(fixture.requests, isEmpty);
  });

  testWidgets(
    'instance search matches the favorite and peers by partial and displayed hashes',
    (tester) async {
      final fixture = FederationFixture();
      final model = fixture.model;
      final hash = '${'a' * 27}12abcdef34${'b' * 27}';
      model.federationPeers = [
        trustedPeer,
        PeerHead(
          uuid: 'local',
          url: '',
          keyHash: hash,
          trust: 'Trust',
          portrait: const InstancePortrait(url: '', name: 'Workshop'),
        ),
        PeerHead(
          uuid: 'hidden',
          url: 'https://hidden.example',
          keyHash: hash,
          trust: 'Blocked',
        ),
      ];
      const favorite = 'open:$devInstanceUrl';
      const local = 'peer:local';
      const remote = 'peer:$peerId';
      await _showPeers(tester, fixture);
      for (final (language, width) in [('ru', 360.0), ('en', 1440.0)]) {
        model.vault.language = language;
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpAndSettle();
        for (final (query, match) in [
          (' 1A1A1 ', favorite),
          (shortFingerprint(localKey), favorite),
          ('WORKSHOP  abCDef', local),
          ('aaaaaaa…bbbbbbb', local),
          ('aAaa…bBbB', local),
          ('AAAAAA-BBBBBB', local),
          ('2b2B2b2', remote),
          ('aaaaaaa…aaaaaaa', ''),
        ]) {
          await tester.enterText(_key('network-search'), query);
          await tester.pumpAndSettle();
          for (final id in [favorite, local, remote, 'peer:hidden']) {
            expect(
              _key(id),
              id == match ? findsOneWidget : findsNothing,
              reason: '$language $id $query',
            );
          }
        }
        expect(tester.takeException(), isNull);
      }
      expect(fixture.requests, isEmpty);
    },
  );

  testWidgets(
    'local and trusted user searches pass partial hashes through the text filter',
    (tester) async {
      final fixture = FederationFixture();
      final peerRoute = 'POST /federation/$peerId/search-users';
      for (final route in ['GET /users', peerRoute]) {
        fixture.replies[route] = (_) => {
          'count': 1,
          'users': [
            {
              'uuid': proposalId,
              'login': 'Alex',
              'hash_public_key': source.owner,
            },
          ],
        };
      }
      await tester.pumpWidget(
        fixture.screen(
          const SingleChildScrollView(
            child: UsersPage(scope: 0, embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(_key('member-search'), ' AbC123 ');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(
        fixture.requests.last.url.queryParameters['search_string'],
        'AbC123',
      );
      expect(_key('user:$proposalId'), findsOneWidget);
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
      await tester.pumpAndSettle();
      await tester.click(find.text('Users'));
      for (final query in [
        'AbC123',
        'abcdef-012345',
        shortFingerprint(source.owner),
      ]) {
        await tester.enterText(_key('peer-query'), ' $query ');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(fixture.routes.last, peerRoute);
        expect(fixture.requests.last.json, {
          'search_string': query,
          'offset': 0,
          'limit': 10,
        });
        expect(_key('peer-user:$proposalId'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'moderation uses regular OpenGost for addresses and table headings',
    (tester) async {
      await _loadFont();
      final fixture = FederationFixture(role: 'Admin');
      final peer = _peer('neighbor', 'Trust', 10);
      fixture.model.vault.language = 'ru';
      fixture.model.federationPeers = [peer];
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final ratio in [1.0, 1.25, 2.0]) {
        tester.view.devicePixelRatio = ratio;
        tester.view.physicalSize = const Size(1010, 880) * ratio;
        await tester.pumpWidget(
          AppScope(
            model: fixture.model,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'OpenGost Type B'),
              home: const WorkspacePage(
                title: 'devunit.pepeunit.com',
                child: FederationDirectory(moderation: true),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final label in [
          'devunit.pepeunit.com',
          'Инстанс',
          'Тип и версия',
          'Доверие',
          peer.label,
        ]) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(label, findRichText: true),
          );
          final style = paragraph.text.style!;
          expect(style.fontFamily, 'OpenGost Type B');
          expect(style.fontWeight, FontWeight.normal, reason: label);
          expect(paragraph.didExceedMaxLines, isFalse, reason: label);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'compact peers retain readable icon counters, flags and missing fields',
    (tester) async {
      await _loadFont();
      final fixture = FederationFixture(role: 'Admin');
      PeerHead peer(int count, String version) {
        final url = 'https://site-$count.example';
        return PeerHead(
          uuid: '$count',
          url: url,
          trust: 'Trust',
          collectionStatus: count == 1 ? 'Error' : 'Success',
          portrait: InstancePortrait(
            url: url,
            version: version,
            users: count + 3,
            repos: count,
            units: count,
            datapipe: version.isEmpty ? null : true,
          ),
        );
      }

      final rows = [
        NetworkInstanceRow.fromPeer(peer(1, '1.7.0')),
        NetworkInstanceRow.fromPeer(peer(123456, '1.12.10')),
        NetworkInstanceRow.fromPeer(peer(23, '')),
        for (var i = 2; i < 16; i++)
          NetworkInstanceRow.fromPeer(peer(i, '1.7.1')),
      ];
      Finder field(int id, Pattern text) => find.descendant(
        of: _key('peer:$id'),
        matching: find.textContaining(text),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final language in ['ru', 'en']) {
        final ru = language == 'ru';
        await tester.pumpWidget(
          AppScope(
            model: fixture.model,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'OpenGost Type B'),
              builder: (_, child) =>
                  ClientFont(family: defaultFontFamily, child: child!),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: NetworkInstancesTable(
                    language: language,
                    rows: rows,
                    order: const NetworkInstanceOrder.federation(),
                    onSort: (_) {},
                    federation: true,
                  ),
                ),
              ),
            ),
          ),
        );
        for (final width in [294.0, 320.0, 390.0, 580.0]) {
          await tester.binding.setSurfaceSize(Size(width, 800));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(_key('network-horizontal-scrollbar'), findsNothing);
          for (final (id, version) in [(1, '1.7.0'), (123456, '1.12.10')]) {
            expect(field(id, version), findsOneWidget);
            expect(
              field(id, RegExp(r'^T$')),
              width == 580 ? findsOneWidget : findsNothing,
            );
          }
          expect(_key('network-rates'), findsNothing);
          expect(field(23, RegExp(r'^T$')), findsNothing);
          for (final (column, asset) in [
            ('users', 'objects/users'),
            ('repositories', 'sections/git'),
            ('units', 'sections/micro'),
          ]) {
            final icon = _key('network-icon:$column');
            final svg = tester.widget<SvgPicture>(icon.first);
            expect(
              (svg.bytesLoader as SvgAssetLoader).assetName,
              'assets/icons/$asset.svg',
            );
            if (width == 580) {
              expect(icon, findsOneWidget);
              expect(
                find.descendant(
                  of: _key('network-column:$column'),
                  matching: icon,
                ),
                findsOneWidget,
              );
              expect(tester.getSize(_key('peer:123456')).height, 44);
            } else {
              expect(
                find.descendant(of: _key('peer:123456'), matching: icon),
                findsOneWidget,
              );
            }
          }
          for (final id in [1, 23, 123456]) {
            for (final label in [
              ru ? 'Репозитории' : 'Repositories',
              ru ? 'Аппараты' : 'Units',
            ]) {
              final count = find.descendant(
                of: find.descendant(
                  of: _key('peer:$id'),
                  matching: find.byTooltip(label),
                ),
                matching: find.text('$id'),
              );
              expect(count, findsOneWidget);
              final paragraph = tester.renderObject<RenderParagraph>(count);
              expect(paragraph.didExceedMaxLines, isFalse);
              expect(paragraph.text.style!.fontSize, greaterThanOrEqualTo(16));
            }
          }
          expect(_key('network-column:messages'), findsNothing);
        }
      }
    },
  );

  testWidgets('the favorite leads trust groups with cached counts and flags', (
    tester,
  ) async {
    final fixture = FederationFixture(role: 'Admin');
    fixture.model.federationPeers = [
      _peer('pending', 'Pending', 500),
      _peer('unknown', 'Trust', null),
      _peer('blocked', 'Blocked', 900),
      _peer('small', 'Trust', 10),
      _peer('new', 'New', 300),
      PeerHead(
        uuid: 'large',
        url: trustedPeer.url,
        keyHash: remoteKey,
        trust: 'Trust',
        collectionStatus: 'Success',
        lastSuccessDatetime: '2026-04-04T00:00:00Z',
        portrait: InstancePortrait(
          url: trustedPeer.url,
          version: '1.7.9',
          users: 123,
          units: 45,
          repos: 67,
          datapipe: true,
          federation: false,
          telegram: true,
        ),
      ),
    ];
    await _showPeers(tester, fixture);
    _expectOrder(tester, [
      'open:${fixture.model.target!.url}',
      'peer:large',
      'peer:small',
      'peer:unknown',
      'peer:new',
      'peer:pending',
      'peer:blocked',
    ]);
    final large = _key('peer:large');
    void checkStatusColors() {
      final favorite = find.descendant(
        of: _key('open:${fixture.model.target!.url}'),
        matching: find.text('Favorite'),
      );
      final trusted = find.descendant(
        of: large,
        matching: find.text('Trusted'),
      );
      final accent = Theme.of(tester.element(favorite)).colorScheme.primary;
      expect(tester.widget<Text>(favorite).style?.color, accent);
      expect(
        tester.widget<Text>(trusted).style?.color,
        WorkspaceStatusTone.success.color,
      );
      expect(accent, isNot(WorkspaceStatusTone.success.color));
    }

    checkStatusColors();
    expect(tester.getSize(large).height, closeTo(44, 1));
    for (final value in ['123', '45', '67', '1.7.9', 'Yes']) {
      expect(
        find.descendant(of: large, matching: find.text(value)),
        findsOneWidget,
      );
    }
    expect(
      find.byTooltip(
        'DataPipe · enabled\nFederation · disabled\nTelegram Bot · enabled',
      ),
      findsOneWidget,
    );
    expect(_key('network-column:lastChecked'), findsNothing);
    expect(_key('network-column:firstSeen'), findsNothing);
    expect(find.textContaining('04.04.2026'), findsNothing);
    await tester.binding.setSurfaceSize(const Size(320, 800));
    await tester.pumpAndSettle();
    checkStatusColors();
    expect(_key('network-horizontal-scrollbar'), findsNothing);
    expect(_key('network-sort'), findsOneWidget);
    expect(_key('network-sort-direction'), findsOneWidget);
    expect(
      find.descendant(of: large, matching: find.byIcon(Icons.check_circle)),
      findsOneWidget,
    );
    for (final value in ['1.7.9', '123', '67', '45']) {
      expect(
        find.descendant(of: large, matching: find.text(value)),
        findsOneWidget,
      );
    }
    expect(fixture.requests, isEmpty);
  });

  testWidgets('sorting all peers resets the page and Trust restores groups', (
    tester,
  ) async {
    final fixture = FederationFixture();
    fixture.model.federationPeers = [
      _peer('new', 'New', 900),
      for (var i = 1; i <= catalogPageSize; i++) _peer('site-$i', 'Trust', i),
    ];
    await _showPeers(tester, fixture);
    final favorite = 'open:${fixture.model.target!.url}';
    final newest = _key('peer:new');
    const largestTrusted = 'peer:site-$catalogPageSize';
    final users = _key('network-column:users');
    expect(newest, findsNothing);
    await tester.click(find.byTooltip('Next'));
    expect(newest, findsOneWidget);
    await tester.click(users);
    _expectOrder(tester, ['peer:new', largestTrusted]);
    expect(_key(favorite), findsNothing);
    await tester.click(users);
    expect(newest, findsNothing);
    expect(_key(favorite), findsNothing);
    _expectOrder(tester, ['peer:site-1', 'peer:site-2']);
    await tester.click(_key('network-column:trust'));
    _expectOrder(tester, [favorite, largestTrusted]);
    expect(newest, findsNothing);
    expect(fixture.requests, isEmpty);
  });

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
      await tester.pumpWidget(_directory(fixture));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Search settings'), findsNothing);
      expect(find.text('Instances · 17'), findsNothing);
      expect(find.text('Trusted · 2'), findsNothing);
      expect(find.text('This instance and trusted peers'), findsOneWidget);
      expect(find.text('This instance only'), findsOneWidget);
      expect(find.text('I/O'), findsOneWidget);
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
      expect(_key('peer-open-address'), findsNothing);
      expect(find.text('Local · v1.7.0'), findsOneWidget);
      expect(find.text('Lab'), findsOneWidget);
      expect(find.textContaining('lab@example.org'), findsOneWidget);
      expect(find.text(shortFingerprint(unlisted)), findsOneWidget);
      expect(find.text('Gateways'), findsOneWidget);
      expect(find.text('Poll'), findsNothing);
      await tester.click(find.text('other.example'));
      expect(find.text('Open by address'), findsOneWidget);
      expect(fixture.routes, ['GET /instance/dashboard/public/versions']);
    },
  );

  for (final trust in ['New', 'Pending']) {
    testWidgets('a $trust address can be opened to make it a favorite', (
      tester,
    ) async {
      if (trust == 'Pending') {
        await tester.binding.setSurfaceSize(const Size(350, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
      }
      final fixture = FederationFixture();
      final peer = _peer('remote', trust, 12);
      final url = canonicalInstanceUrl(peer.url);
      fixture.model.federationPeers = [peer];
      fixture.model.portraits[url] = InstancePortrait(
        url: url,
        version: '1.7.0',
      );
      fixture.replies['GET /instance/dashboard/public/versions'] = (_) => {};
      await tester.pumpWidget(_directory(fixture));
      await tester.pumpAndSettle();
      await tester.click(_key('peer:remote'));
      expect(find.byType(PeerSearch), findsNothing);
      expect(_key('peer-portrait'), findsOneWidget);
      expect(
        tester.widget<CatalogButton>(_key('peer-open-address')).primary,
        isTrue,
      );
      await tester.click(_key('peer-open-address'));
      expect(tester.widget<InstancePage>(find.byType(InstancePage)).url, url);
      final favorite = tester.widget<CatalogButton>(_key('instance-favorite'));
      expect(favorite.label, 'Make favorite');
      expect(favorite.primary, isTrue);
      expect(favorite.onPressed, isNotNull);
      expect(fixture.model.target!.url, devInstanceUrl);
      expect(fixture.routes, ['GET /instance/dashboard/public/versions']);
    });
  }

  testWidgets('the phone selector loads only the chosen peer section', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = FederationFixture();
    for (final kind in ['units', 'users']) {
      fixture.replies['POST /federation/$peerId/search-$kind'] = (_) => {
        'count': 0,
        kind: [],
      };
    }
    await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
    await tester.pumpAndSettle();
    expect(_key('peer-portrait'), findsOneWidget);
    expect(fixture.requests, isEmpty);
    for (final section in ['Units', 'Users', 'Overview']) {
      await tester.click(_key('peer-sections'));
      await tester.click(find.text(section));
      expect(
        _key('peer-portrait'),
        section == 'Overview' ? findsOneWidget : findsNothing,
      );
    }
    expect(fixture.routes, [
      'POST /federation/$peerId/search-units',
      'POST /federation/$peerId/search-users',
    ]);
    expect(tester.takeException(), isNull);
  });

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
      expect(find.textContaining('Blocked · 1'), findsNothing);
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

  testWidgets('a late peer search cannot populate a new session', (
    tester,
  ) async {
    final fixture = FederationFixture();
    final slow = Completer<Object?>();
    fixture.replies['POST /federation/$peerId/search-units'] = (_) =>
        slow.future;
    await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Units'));
    await tester.pump();
    await tester.pump();
    expect(fixture.requests, hasLength(1));
    fixture.model.target!.token = 'another-session';
    await tester.pumpWidget(fixture.screen(PeerPage(uuid: trustedPeer.uuid)));
    slow.complete({
      'count': 1,
      'units': [
        {'uuid': inputUnit, 'name': 'Old result'},
      ],
    });
    await tester.pumpAndSettle();
    expect(find.byType(PeerSearch), findsNothing);
    expect(find.text('Old result'), findsNothing);
    expect(fixture.requests, hasLength(1));
  });

  testWidgets('a background poll keeps the overview until a manual refresh', (
    tester,
  ) async {
    final fixture = FederationFixture(role: 'Admin')..stubRefresh();
    fixture.replies['POST /peers/$peerId/scan'] = (_) => http.Response('', 202);
    fixture.replies['GET /peers'] = (_) => {
      'count': 1,
      'peers': [
        {
          'uuid': peerId,
          'url': trustedPeer.url,
          'instance_key_hash': remoteKey,
          'trust_status': 'Trust',
        },
      ],
    };
    await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
    await tester.pumpAndSettle();
    await tester.click(_key('peer-action:scan'));
    final message = find.text(
      'Polling continues in the background. Refresh the profile later.',
    );
    expect(message, findsOneWidget);
    expect(fixture.requests.single.url.queryParameters['wait'], 'true');
    await tester.click(find.text('Refresh'));
    expect(message, findsNothing);
    expect(_key('peer-portrait'), findsOneWidget);
    expect(fixture.requests, hasLength(3));
  });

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
      fixture.replies['POST /federation/$peerId/search-units'] = (r) {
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
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
      await tester.pumpAndSettle();
      await tester.click(find.text('Units'));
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
      fixture.replies['POST /federation/$peerId/search-users'] = (_) => {
        'count': 1,
        'users': [
          {
            'uuid': proposalId,
            'login': 'Alex',
            'hash_public_key': source.owner,
          },
        ],
      };
      fixture.replies['POST /federation/$peerId/search-units'] = (_) => {
        'count': 1,
        'units': [
          {'uuid': inputUnit, 'name': 'Lamp'},
        ],
      };
      final list = 'POST /federation/$peerId/list-unit-io';
      fixture.replies[list] = (_) => {
        'owner_key_hash': destination.owner,
        'unit_ios': [
          {'uuid': inputIo, 'name': 'power', 'type': 'Input'},
        ],
      };
      await tester.pumpWidget(fixture.screen(const PeerPage(uuid: peerId)));
      await tester.pumpAndSettle();
      await tester.click(find.text('Users'));
      await tester.click(_key('peer-user:$proposalId'));
      await tester.click(_key('peer-unit:$inputUnit'));
      expect(
        find.textContaining('does not match the selected user'),
        findsOneWidget,
      );
      expect(_key('peer-topic:$inputIo'), findsNothing);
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
