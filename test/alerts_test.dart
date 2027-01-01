import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/alerts/notice.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/desktop/desktop_channel.dart';
import 'package:pepeunit_client/features/alerts/alerts_chrome.dart';
import 'package:pepeunit_client/features/alerts/alerts_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/network_view.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/registry/repo.dart';

import 'support/local_account.dart';

void main() {
  test('role hides notification types the backend will not send', () {
    expect(noticeTypesForRole('User'), [
      'UnitDailySummary',
      'DataPipeAlert',
      'FederationLink',
      'FirmwareUpdateFailed',
      'ExportAccount',
      'ImportAccount',
      'UpdateRepo',
    ]);
    expect(noticeTypesForRole('Admin'), [
      'InstanceDailyState',
      'UnitDailySummary',
      'DataPipeAlert',
      'FederationLink',
      'FirmwareUpdateFailed',
      'ExportAccount',
      'ImportAccount',
      'IntegrationTests',
      'ScanAllPeers',
      'ScanPeer',
      'UpdateAllRepos',
      'UpdateRepo',
      'UpdateAllUnitsFirmware',
    ]);
    expect(noticeTypesForRole('Owner'), [
      'InstanceDailyState',
      'InstanceResourceLimit',
      'FederationKeyMismatch',
      'FederationPending',
      ...noticeTypesForRole('Admin').skip(1),
      'RebootInstance',
    ]);
    expect(noticeTypesForRole(null), noticeTypesForRole('User'));
  });

  test('unfiltered requests omit new type names on older servers', () async {
    const type = 'FederationPending';
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      return http.Response('{"notifications":[],"total_count":0}', 200);
    });
    final model = AppModel(store: MemoryVaultStore(), client: client);
    addTearDown(model.dispose);
    await model.load();
    useLocalAccount(model.vault);
    final target = InstanceRecord(
      url: devInstanceUrl,
      token: 't',
      role: 'Owner',
      active: true,
    );
    model.vault.instances.add(target);
    for (final version in ['1.6.0', '1.7.0', '1.8.0', '1.8.1']) {
      model.portraits[target.url] = InstancePortrait(
        url: target.url,
        version: version,
      );
      await model.listNotices(offset: 0, limit: 10);
      expect(
        requests.last.queryParametersAll['type'] ?? [],
        isNot(contains(type)),
      );
      expect(model.noticeQuery.types.contains(type), version != '1.6.0');
    }
    expect(requests.last.queryParameters, isNot(contains('type')));
    for (final role in ['Admin', 'User']) {
      target.role = role;
      expect(model.toggleNoticeType(type), isFalse);
      await model.listNotices(offset: 0, limit: 10);
      expect(model.noticeQuery.types, isNot(contains(type)));
      expect(
        requests.last.queryParametersAll['type'] ?? [],
        isNot(contains(type)),
      );
    }

    target.role = 'Owner';
    model.noticeQuery
      ..tuned = true
      ..types.clear();
    final beforeEmptyFilter = requests.length;
    expect((await model.listNotices(offset: 0, limit: 10)).items, isEmpty);
    expect(requests, hasLength(beforeEmptyFilter));
    expect(model.toggleNoticeType(type), isTrue);
    await model.listNotices(offset: 0, limit: 10);
    expect(requests.last.queryParametersAll['type'], [type]);
  });

  testWidgets('a newly detected instance is an owner notice without actions', (
    tester,
  ) async {
    const type = 'FederationPending';
    const summary = 'A new instance is awaiting approval';
    const table = '| Instance | example.test |';
    final frame = jsonEncode({
      'uuid': 'new-instance',
      'type': type,
      'small_text': summary,
      'table_text': table,
    });
    final notice = SseBuffer().add('data: $frame\n\n').single;
    final api = _NoticeApi(notice: notice);
    final model = await _signedIn(api);
    addTearDown(model.dispose);
    model.target!.role = 'Owner';
    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      version: '1.7.0',
    );
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/alerts';
    addTearDown(platform.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();
    expect(api.requests.last.types, isNull);
    expect(model.noticeQuery.accepts(notice), isTrue);
    expect(find.text('Обнаружен новый инстанс'), findsOneWidget);
    expect(find.text(summary), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notice:new-instance')));
    await tester.pumpAndSettle();
    expect(api.marked, ['new-instance']);
    expect(find.text(table), findsOneWidget);
    expect(find.text('Проверить инстанс'), findsNothing);
    expect(find.text('Открыть инстанс'), findsNothing);
    expect(find.text('Открыть связи'), findsNothing);
    await model.setLanguage('en');
    await tester.pumpAndSettle();
    expect(find.text('New instance detected'), findsOneWidget);
    expect(find.text(table), findsOneWidget);
    expect(model.toggleNoticeType(type), isTrue);
    await tester.pumpAndSettle();
    expect(api.requests.last.types, isNot(contains(type)));
    expect(model.noticeQuery.accepts(notice), isFalse);
  });

  test(
    'notice requests discard stale types and keep selected alerts',
    () async {
      final api = _NoticeApi();
      final model = await _signedIn(api);
      addTearDown(model.dispose);
      model.noticeQuery
        ..tuned = true
        ..types.addAll(['RetiredOperation', 'FirmwareUpdateFailed']);

      await model.listNotices(offset: 0, limit: 10);

      expect(api.requests.single.types, ['FirmwareUpdateFailed']);
      expect(model.noticeQuery.types, {'FirmwareUpdateFailed'});
      expect(model.toggleNoticeType('RetiredOperation'), isFalse);
    },
  );

  test('a key mismatch names the peer only for the owner on 1.7', () {
    const type = 'FederationKeyMismatch';
    const text = 'Ключ инстанса изменился. Сверьте отпечаток с владельцем.';
    final alert = Notice.fromJson({
      'type': type,
      'small_text': text,
      'data': {'url': 'https://other.example', 'instance_key_hash': 'a' * 64},
    }).copyWith(isRead: true);
    expect(alert.peer?.keyHash, 'a' * 64);
    expect(noticeSummary('ru', alert), contains('https://other.example'));
    expect(noticeSummary('en', alert), contains(text));
    expect(noticeSummary('en', alert), noticeSummary('ru', alert));
    expect(
      noticeTypesForRole('Owner', federation: false),
      isNot(contains(type)),
    );
    expect(noticeTypesForRole('Owner'), contains(type));
    expect(noticeTypesForRole('Admin'), isNot(contains(type)));
  });

  test('a key mismatch keeps a domain supplied by the server only once', () {
    for (final host in ['other.example', 'other.example:8443']) {
      final text = '$host · Ключ инстанса изменился';
      final notice = Notice.fromJson({
        'type': 'FederationKeyMismatch',
        'small_text': text,
        'data': {
          'url': 'https://$host/api/v1/instance',
          'instance_key_hash': 'a' * 64,
        },
      });
      expect(noticeSummary('ru', notice), text);
      expect(noticeSummary('en', notice), text);
    }
  });

  test('operation links require an identifier for this operation', () {
    for (final type in ['ScanPeer', 'UpdateRepo', 'FederationPending']) {
      final legacy = Notice.fromJson({
        'type': type,
        'small_text': 'example.test',
        'table_text': 'https://example.test/a/b',
      });
      expect(legacy.repositoryUuid, isNull);
      expect(legacy.peerUuid, isNull);
      final unrelated = Notice.fromJson({
        'type': type,
        'data': {
          'repository_uuid': type == 'UpdateRepo' ? '' : 'repo-1',
          'peer_uuid': type == 'ScanPeer' ? '' : 'peer-1',
        },
      });
      expect(unrelated.repositoryUuid, isNull);
      expect(unrelated.peerUuid, isNull);
    }
  });

  testWidgets('sync and poll open the matching cards after marking read', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final event = jsonEncode({
      'uuid': 'sync',
      'type': 'UpdateRepo',
      'small_text': 'git.example/a/b · Success',
      'table_text': 'https://git.example/a/b',
      'data': {
        'repository_uuid': 'repo-1',
        'repository_url': 'https://git.example/a/b',
      },
    });
    final api = _NoticeApi(notice: SseBuffer().add('data: $event\n\n').single);
    api.rows.add(
      Notice.fromJson({
        'uuid': 'poll',
        'type': 'ScanPeer',
        'small_text': 'Scan complete',
        'data': {'peer_uuid': 'peer-1', 'url': '', 'instance_key_hash': ''},
      }),
    );
    final model = await _signedIn(api);
    addTearDown(model.dispose);
    model.target!.role = 'Admin';
    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      version: '1.7.0',
    );
    model.federationPeers = const [
      PeerHead(uuid: 'peer-1', url: '', trust: 'Pending'),
    ];
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/alerts';
    addTearDown(platform.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(AlertsPage)));
    await tester.tap(find.byKey(const ValueKey('notice:sync')));
    await tester.pumpAndSettle();
    expect(find.text('Открыть инстанс'), findsNothing);
    await tester.tap(find.text('Открыть репозиторий'));
    await tester.pumpAndSettle();
    expect(api.repoReads, ['repo-1']);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Открыть репозиторий'), findsOneWidget);

    tester.view.physicalSize = const Size(1440, 900);
    await model.setLanguage('en');
    await tester.pumpAndSettle();
    expect(find.text('Open repository'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notice:poll')));
    await tester.pumpAndSettle();
    expect(find.text('Open repository'), findsNothing);
    expect(api.marked, ['sync', 'poll']);
    await tester.tap(find.text('Open instance'));
    await tester.pumpAndSettle();
    expect(find.text('Local · peer-1'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test(
    'link navigation follows the status regardless of the message language',
    () {
      Notice link(String text, [String? status]) {
        final json = jsonEncode({
          'type': 'FederationLink',
          'small_text': text,
          if (status != null) 'data': {'status': status},
        });
        return SseBuffer().add('data: $json\n\n').single.copyWith(isRead: true);
      }

      final pending = link('Ожидает подписи', 'Pending');
      expect(pending.isPendingLink, isTrue);
      expect(noticeSummary('en', pending), 'Ожидает подписи');
      expect(noticeSummary('ru', link('Active', 'Active')), 'Active');
      expect(link('Активна', 'Active').isPendingLink, isFalse);
      expect(link('Pending').isPendingLink, isTrue);
      expect(noticeSummary('ru', link('Pending')), 'Ожидает подписи');
    },
  );

  test('notice time is month.day hour:minute in the client zone', () {
    expect(noticeWhen('2026-10-30T12:04:00Z', '180'), '10.30 15:04');
    expect(noticeWhen('2026-10-30T14:04:00+02:00', '0'), '10.30 12:04');
    expect(noticeWhen('2026-01-02T23:30:00Z', '-120'), '01.02 21:30');
    expect(noticeWhen('', '0'), '');
  });

  test('the list opens on tick 3 and pages only past the last tick', () {
    expect(headPageLimit(1), 4);
    expect(headPageLimit(searchScaleTick), 10);
    expect(headPageLimit(scaleTickMax), 16);
    expect(listCanBack(offset: 0, count: 40), isFalse);
    expect(listCanBack(offset: 10, count: 16), isFalse);
    expect(listCanBack(offset: 10, count: 17), isTrue);
    expect(listCanForward(offset: 0, limit: 10, count: 16), isFalse);
    expect(listCanForward(offset: 0, limit: 10, count: 17), isTrue);
    final board = noticesBoard(tick: searchScaleTick, uuids: const ['a', 'b']);
    expect(board.slots.map((slot) => slot.id), [
      'back',
      'filter',
      'types',
      'notice:a',
      'notice:b',
    ]);
    expect(board.canZoomIn, isTrue);
  });

  test('a stream frame becomes a notice and a comment does not', () {
    final buffer = SseBuffer();
    expect(buffer.add(': connected\n\n'), isEmpty);
    const uuid = '11111111-1111-1111-1111-111111111111';
    final raw = jsonEncode({
      'uuid': uuid,
      'create_datetime': '2026-10-30T12:04:00Z',
      'type': 'DataPipeAlert',
      'small_text': 'boom',
      'table_text': 'unit | 1',
      'is_read': false,
    });
    expect(buffer.add('data: $raw'), isEmpty);
    final found = buffer.add('\n\n');
    expect(found, hasLength(1));
    expect(found.single.uuid, uuid);
    expect(found.single.smallText, 'boom');
    expect(found.single.isRead, isFalse);
    expect(found.single.bigText, '');
  });

  testWidgets('the visible list refreshes its current page and filter', (
    tester,
  ) async {
    final api = _NoticeApi();
    api.rows = [
      for (var i = 0; i < 20; i++)
        Notice(
          uuid: 'read-$i',
          created: '',
          type: 'DataPipeAlert',
          smallText: 'row $i',
          tableText: '',
          isRead: true,
        ),
    ];
    final model = await _signedIn(api);
    final platform = tester.binding.platformDispatcher;
    platform.defaultRouteNameTestValue = '/alerts';
    addTearDown(platform.clearDefaultRouteNameTestValue);
    model.setNoticeRead('read');
    model.toggleNoticeType('UnitDailySummary');
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Следующие'));
    await tester.pumpAndSettle();
    final request = api.requests.last;
    expect(request.offset, 12);
    expect(request.isRead, isTrue);
    expect(request.types, isNot(contains('UnitDailySummary')));
    expect(find.text('row 11'), findsNothing);

    api.rows.insert(0, api.notice.copyWith(isRead: true));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(api.requests.last.offset, request.offset);
    expect(api.requests.last.limit, request.limit);
    expect(api.requests.last.isRead, request.isRead);
    expect(api.requests.last.types, request.types);
    expect(find.text('row 11'), findsOneWidget);

    final router = GoRouter.of(tester.element(find.byType(AlertsPage)));
    unawaited(router.push('/alerts/types'));
    await tester.pumpAndSettle();
    final paused = api.requests.length;
    await tester.pump(const Duration(seconds: 14));
    expect(api.requests, hasLength(paused));

    api.rows = api.rows.take(3).toList();
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(api.requests.last.offset, 0);
    expect(find.bySemanticsLabel('1-3 из 3'), findsOneWidget);

    router.go('/');
    await tester.pumpAndSettle();
    final closed = api.requests.length;
    await tester.pump(const Duration(seconds: 7));
    expect(api.requests, hasLength(closed));
  });

  testWidgets('alert search finds matches beyond the first archive page', (
    tester,
  ) async {
    final api = _NoticeApi()
      ..rows = [
        for (var index = 0; index < 123; index++)
          Notice(
            uuid: 'n-$index',
            created: '',
            type: 'DataPipeAlert',
            smallText: index >= 110 ? 'needle $index' : 'row $index',
            tableText: '',
            isRead: false,
          ),
      ];
    final model = await _signedIn(api);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'needle');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.requests.map((request) => request.offset), [0, 0, 100]);
    expect(find.text('1-12 из 13'), findsOneWidget);
    expect(find.text('needle 110'), findsOneWidget);

    await tester.tap(find.byTooltip('Следующие'));
    await tester.pumpAndSettle();
    expect(find.text('13-13 из 13'), findsOneWidget);
    expect(find.text('needle 122'), findsOneWidget);
    expect(api.requests, hasLength(3));
  });

  testWidgets('search finds addresses omitted from the alert preview', (
    tester,
  ) async {
    final api = _NoticeApi()
      ..rows = [
        for (final (type, detail) in [
          ('ScanPeer', 'remote.example:8443'),
          ('UpdateRepo', 'https://git.example/group/project.git'),
          ('UpdateAllRepos', 'https://git.example/team/sensor.git'),
          ('ScanAllPeers', 'peer.example'),
          ('FederationPending', 'abcde01…3426fba'),
        ])
          Notice(
            uuid: type,
            created: '',
            type: type,
            smallText: 'Preview',
            tableText: '| $detail |',
            isRead: false,
          ),
      ];
    final model = await _signedIn(api);
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    for (final (query, type) in [
      ('REMOTE.EXAMPLE:8443', 'ScanPeer'),
      ('group/project.git', 'UpdateRepo'),
      ('team/sensor', 'UpdateAllRepos'),
      ('peer.example', 'ScanAllPeers'),
      ('3426FBA', 'FederationPending'),
    ]) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Preview'), findsOneWidget);
      expect(find.byKey(ValueKey('notice:$type')), findsOneWidget);
    }
  });

  testWidgets('a slow refresh cannot restore a notice marked read', (
    tester,
  ) async {
    final api = _NoticeApi();
    final model = await _signedIn(api);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    final pending = Completer<({int count, List<Notice> items})>();
    api.nextPage = pending.future;
    await tester.pump(const Duration(seconds: 7));
    expect(api.requests, hasLength(2));
    await tester.pump(const Duration(seconds: 7));
    expect(api.requests, hasLength(2));

    await tester.tap(find.bySemanticsLabel('Оповещение DataPipe'));
    await tester.pumpAndSettle();
    expect(api.marked, ['n-1']);
    pending.complete((count: 1, items: [api.notice]));
    await tester.pumpAndSettle();
    expect(model.notices!.items, isEmpty);
    expect(model.unreadCount, 0);
    expect(find.text('unit | 1'), findsOneWidget);
  });

  testWidgets('a card opens its table and is marked read', (tester) async {
    final api = _NoticeApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('К прочтению'), findsNothing);
    expect(find.text('Прочитать все'), findsOneWidget);
    await tester.tap(find.text('Фильтры'));
    await tester.pumpAndSettle();
    expect(find.text('К прочтению'), findsOneWidget);
    await tester.tap(find.text('Фильтры'));
    await tester.pumpAndSettle();
    expect(find.text('boom'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Оповещение DataPipe'));
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsOneWidget);
    expect(api.marked, ['n-1']);
    expect(model.unreadCount, 0);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    final title = find.text('Уведомления');
    final readAll = find.bySemanticsLabel('Прочитать все');
    expect(tester.getCenter(readAll).dy, tester.getCenter(title).dy);
    expect(tester.getSize(readAll).width, greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wide inbox keeps the list and the newly selected message visible',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const second = Notice(
        uuid: 'n-2',
        created: '',
        type: 'FirmwareUpdateFailed',
        smallText: 'Zigbee Station firmware update failed',
        tableText: 'Firmware rollback failed',
        unit: (uuid: 'zigbee', name: 'Zigbee Station'),
        isRead: true,
      );
      final api = _NoticeApi();
      final pending = Completer<Notice>();
      api.rows.add(second);
      api.nextRead = pending.future;
      final model = await _signedIn(api);
      model.setNoticeRead('all');
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notice:n-1')));
      await tester.pump();
      expect(find.text('unit | 1'), findsOneWidget);
      expect(find.text('Zigbee Station'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('notice:n-2')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Firmware rollback failed'), findsOneWidget);
      pending.complete(api.notice.copyWith(isRead: true));
      await tester.pumpAndSettle();
      expect(find.text('Firmware rollback failed'), findsOneWidget);
      expect(find.text('unit | 1'), findsNothing);
      expect(api.marked, ['n-1']);
    },
  );

  testWidgets('wrapped notice selections copy intact with a Russian layout', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = 'aF29' * 16;
    final table = '| Результат | $key |';
    final api = _NoticeApi(
      notice: Notice.fromJson({
        'uuid': 'wrapped',
        'type': 'ExportAccount',
        'small_text': 'Экспорт аккаунта',
        'table_text': table,
      }),
    );
    final model = await _signedIn(api);
    addTearDown(model.dispose);
    String? primary;
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktopChannel, (call) async {
      if (call.method == 'setPrimarySelection') {
        primary = call.arguments as String;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(desktopChannel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notice:wrapped')));
    await tester.pumpAndSettle();
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byWidgetPredicate(
        (widget) => widget is RichText && widget.text.toPlainText() == table,
      ),
    );
    final start = table.indexOf(key);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + key.length),
    );
    expect(boxes.last.top, greaterThan(boxes.first.top));
    expect(paragraph.size.width, lessThanOrEqualTo(360));
    final mouse = await tester.startGesture(
      paragraph.localToGlobal(
        boxes.first.toRect().centerLeft + const Offset(1, 0),
      ),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveTo(
      paragraph.localToGlobal(
        boxes.last.toRect().centerRight - const Offset(1, 0),
      ),
    );
    await mouse.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(primary, key);
    expect(copied, isNull);
    await tester.sendKeyDownEvent(
      LogicalKeyboardKey.controlLeft,
      platform: 'web',
    );
    await tester.sendKeyEvent(
      LogicalKeyboardKey('с'.codeUnitAt(0)),
      platform: 'web',
      physicalKey: PhysicalKeyboardKey.keyC,
      character: 'с',
    );
    await tester.sendKeyUpEvent(
      LogicalKeyboardKey.controlLeft,
      platform: 'web',
    );
    await tester.pump();
    expect(copied, key);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('archive notices copy the key alone and preserve import errors', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final key = 'aF' * 32;
    final border = '+----------+${'-' * 66}+';
    final exported =
        '$border\n| Export Account |\n$border\n'
        '| Status   | Success |\n'
        '| Started  | 2026-12-28T07:15:00Z |\n'
        '| Finished | 2026-12-28T07:15:01Z |\n'
        '| Result   | $key |\n$border';
    final ruKey = '1c' * 32;
    final russian =
        '$border\n| Экспорт аккаунта |\n$border\n'
        '| Статус    | Успешно |\n'
        '| Результат | $ruKey |\n$border';
    const failed =
        '| Status | Error |\n| Result | owner/repo.git, tag v1.0 — Repository tag is no longer available |';
    final api =
        _NoticeApi(
            notice: Notice.fromJson({
              'uuid': 'export',
              'type': 'ExportAccount',
              'small_text': 'ExportAccount: Success',
              'table_text': exported,
            }),
          )
          ..rows.add(
            Notice.fromJson({
              'uuid': 'export-ru',
              'type': 'ExportAccount',
              'small_text': 'Экспорт аккаунта: Успешно',
              'table_text': russian,
            }),
          )
          ..rows.add(
            Notice.fromJson({
              'uuid': 'import',
              'type': 'ImportAccount',
              'small_text': 'ImportAccount: Error',
              'table_text': failed,
            }),
          );
    final model = await _signedIn(api);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Экспорт аккаунта'), findsNWidgets(2));
    expect(find.text('ExportAccount: Success'), findsOneWidget);
    expect(find.textContaining(key), findsNothing);
    expect(find.textContaining(ruKey), findsNothing);
    await tester.tap(find.byKey(const ValueKey('notice:export')));
    await tester.pumpAndSettle();
    expect(find.text(exported), findsOneWidget);
    expect(copied, isNull);
    await tester.tap(find.text('Скопировать ключ'));
    await tester.pumpAndSettle();
    expect(copied, key);
    await model.setLanguage('en');
    await tester.pumpAndSettle();
    Future<void> tapVisible(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tapVisible(find.text('Экспорт аккаунта: Успешно'));
    expect(find.text(russian), findsOneWidget);
    await tapVisible(find.text('Copy key'));
    expect(copied, ruKey);
    await tapVisible(find.byKey(const ValueKey('notice:import')));
    expect(find.text(failed), findsOneWidget);
    expect(find.text('Copy key'), findsNothing);
    await tapVisible(find.text('Copy'));
    expect(copied, failed);
    expect(tester.takeException(), isNull);
  });

  testWidgets('older export notices expose keys without archive names', (
    tester,
  ) async {
    final key = 'b7' * 32;
    final oldTable = '| Account Export Key |\n| Result | $key |';
    final api = _NoticeApi(
      notice: Notice.fromJson({
        'uuid': 'legacy',
        'type': 'ExportAccount',
        'small_text': 'Account export key',
        'table_text': '| Archive | old.cms |\n| Key | $key |',
        'big_text': 'old.cms\n$key',
      }),
    );
    api.rows.add(
      Notice.fromJson({
        'uuid': 'result',
        'type': 'ExportAccount',
        'small_text': 'Account Export Key',
        'table_text': oldTable,
      }),
    );
    final model = await _signedIn(api);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('notice:legacy')));
    await tester.pumpAndSettle();
    expect(find.textContaining('old.cms'), findsNothing);
    expect(find.text(key), findsOneWidget);
    expect(find.text('Скопировать ключ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notice:result')));
    await tester.pumpAndSettle();
    expect(find.text(oldTable), findsOneWidget);
    expect(find.text('Скопировать ключ'), findsOneWidget);
  });

  testWidgets('copy and a tap on the table leave the notice open', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final api = _NoticeApi();
    final model = await _signedIn(api);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Оповещение DataPipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скопировать'));
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsOneWidget);
    await tester.tap(find.text('unit | 1'));
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsNothing);
  });

  testWidgets('a tap outside the table leaves the workspace open', (
    tester,
  ) async {
    final api = _NoticeApi();
    final model = await _signedIn(api);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Оповещение DataPipe'));
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('unit | 1'), findsNothing);
  });

  testWidgets('an integration log opens with line numbers and copy', (
    tester,
  ) async {
    final api = _NoticeApi(
      notice: const Notice(
        uuid: 'n-1',
        created: '2026-10-30T12:04:00Z',
        type: 'IntegrationTests',
        smallText: 'pytest',
        tableText: '',
        bigText: 'alpha\nbeta',
        isRead: false,
      ),
    );
    final model = await _signedIn(api);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: AlertsPage(scope: searchScaleTick)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Интеграционные тесты'));
    await tester.pumpAndSettle();
    expect(find.text('Результаты тестов'), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsOneWidget);
    expect(find.bySemanticsLabel('Назад'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Скопировать'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('alpha'), findsNothing);
    expect(api.marked, ['n-1']);
  });
}

Future<AppModel> _signedIn(_NoticeApi api) async {
  final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
  await model.load();
  useLocalAccount(model.vault);
  model.vault.instances.add(
    InstanceRecord(url: devInstanceUrl, token: 't', role: 'User', active: true),
  );
  return model;
}

class _NoticeApi extends PepeunitApi {
  _NoticeApi({this.notice = _pipe})
    : rows = [notice],
      super('https://devunit.pepeunit.com');

  static const _pipe = Notice(
    uuid: 'n-1',
    created: '2026-10-30T12:04:00Z',
    type: 'DataPipeAlert',
    smallText: 'boom',
    tableText: 'unit | 1',
    isRead: false,
  );

  final Notice notice;
  List<Notice> rows;
  Future<({int count, List<Notice> items})>? nextPage;
  Future<Notice>? nextRead;
  final requests =
      <({int offset, int limit, bool? isRead, List<String>? types})>[];
  final marked = <String>[];
  final repoReads = <String>[];

  @override
  Future<RegistryRepo> readRepo(String token, String uuid) async {
    repoReads.add(uuid);
    return RegistryRepo.fromJson({
      'uuid': uuid,
      'repository_url': 'https://git.example/a/b',
    });
  }

  @override
  Future<({int count, List<Notice> items})> notices({
    required String token,
    required int offset,
    required int limit,
    bool? isRead,
    List<String>? types,
  }) async {
    requests.add((offset: offset, limit: limit, isRead: isRead, types: types));
    final pending = nextPage;
    nextPage = null;
    if (pending != null) return pending;
    return (count: rows.length, items: rows.skip(offset).take(limit).toList());
  }

  @override
  Future<Notice> markNoticeRead(String token, String uuid) async {
    marked.add(uuid);
    final pending = nextRead;
    nextRead = null;
    if (pending != null) return pending;
    return rows.firstWhere((item) => item.uuid == uuid).copyWith(isRead: true);
  }
}
