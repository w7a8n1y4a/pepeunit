import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:url_launcher/link.dart';
import 'package:pepeunit_client/features/network/line_cell.dart';
import 'package:pepeunit_client/registry/repo.dart';
import 'package:pepeunit_client/features/registry/registry_chrome.dart';
import 'package:pepeunit_client/hive/hint.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/instance_overview_charts.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

import 'support/local_account.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  String? clipboard;
  setUp(() {
    clipboard = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
  });
  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  Future<void> showCell(WidgetTester tester, MetricsCell cell) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox.square(dimension: 240, child: cell)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> copySelection(WidgetTester tester) async {
    final selection = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    selection.selectAll(SelectionChangedCause.keyboard);
    await tester.pump();
    selection.contextMenuButtonItems
        .firstWhere((item) => item.type == ContextMenuButtonType.copy)
        .onPressed!();
    await tester.pump();
  }

  testWidgets('selection copies only the active summary page', (tester) async {
    await showCell(
      tester,
      const MetricsCell(
        lines: ['fallback'],
        pages: [
          SummaryPage(title: 'Metrics', lines: ['Users 12', 'Units 34']),
          SummaryPage(title: 'Status', lines: ['Ready', 'Ping 5 ms']),
        ],
      ),
    );
    expect(find.bySemanticsLabel('Copy'), findsNothing);
    await copySelection(tester);
    expect(clipboard, 'Users 12\nUnits 34');
    await tester.tap(find.bySemanticsLabel('Next'));
    await tester.pumpAndSettle();
    await copySelection(tester);
    expect(clipboard, 'Ready\nPing 5 ms');
    await tester.tap(find.bySemanticsLabel('Previous'));
    await tester.pumpAndSettle();
    await copySelection(tester);
    expect(clipboard, 'Users 12\nUnits 34');
  });

  testWidgets('a single-page summary supports copying selected text', (
    tester,
  ) async {
    await showCell(
      tester,
      const MetricsCell(lines: ['Device abc123', 'Target def456']),
    );
    expect(find.bySemanticsLabel('Copy'), findsNothing);
    await copySelection(tester);
    expect(clipboard, 'Device abc123\nTarget def456');
  });

  testWidgets('a touch hold selects summary text instead of opening its hint', (
    tester,
  ) async {
    var hints = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HintHost(
            has: (_, _) => true,
            open: (_, _, _, _) => hints++,
            child: const Center(
              child: SizedBox.square(
                dimension: 240,
                child: HintTarget(
                  id: 'summary',
                  title: 'Summary',
                  color: Colors.orange,
                  child: MetricsCell(lines: ['Selectable summary']),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Selectable summary'));
    await tester.pumpAndSettle();
    expect(hints, 0);
    tester
        .state<SelectableRegionState>(find.byType(SelectableRegion))
        .contextMenuButtonItems
        .firstWhere((item) => item.type == ContextMenuButtonType.copy)
        .onPressed!();
    await tester.pump();
    expect(clipboard, isNotEmpty);
  });

  testWidgets('full repo errors wrap and scroll within the cell', (
    tester,
  ) async {
    final error = 'Failed to synchronize repository: ${'long-path/' * 40}\nEND';
    final repo = RegistryRepo.fromJson({'sync_error': error});
    final page = repoSummaries(repo, 'en').firstWhere((p) => p.title == 'Sync');
    expect(page.lines, [error]);
    await showCell(tester, MetricsCell(lines: page.lines));

    final textSize = tester.getSize(find.text(error));
    expect(textSize.width, lessThanOrEqualTo(240 * 0.7));
    expect(textSize.height, greaterThan(240));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
    await copySelection(tester);
    expect(clipboard, error);
  });

  testWidgets('the first repo line is a selectable link in the section color', (
    tester,
  ) async {
    const url = 'https://gitlab.com/pepe/unit.git';
    final repo = RegistryRepo.fromJson({
      'repository_url': url,
      'platform': 'Gitlab',
      'is_public_repository': true,
    });
    final pages = repoSummaries(repo, 'ru');
    expect(pages, hasLength(1));
    final launches = <MethodCall>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      launches.add(call);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await showCell(
      tester,
      MetricsCell(
        lines: const [],
        linkColor: registryColor,
        pages: [
          for (final page in pages)
            SummaryPage(
              title: page.title,
              lines: page.lines,
              firstLineUrl: page.firstLineUrl,
            ),
        ],
      ),
    );
    expect(find.text(url), findsNothing);
    expect(find.bySemanticsLabel('Copy'), findsNothing);
    final label = pages.first.lines.first;
    expect(label, 'Публичный · Гитлаб');
    final text = tester.widget<Text>(find.text(label));
    expect(text.style?.color, registryColor);
    expect(text.style?.decoration, TextDecoration.none);
    final linkStyle = tester
        .widget<RichText>(
          find.descendant(
            of: find.text(label),
            matching: find.byType(RichText),
          ),
        )
        .text
        .style!;
    final plainStyle = tester
        .widget<RichText>(
          find.descendant(
            of: find.text(pages.first.lines.last),
            matching: find.byType(RichText),
          ),
        )
        .text
        .style!;
    expect(linkStyle.copyWith(color: plainStyle.color), plainStyle);
    expect(tester.widget<Link>(find.byType(Link)).target, LinkTarget.blank);
    await copySelection(tester);
    expect(clipboard, pages.first.lines.join('\n'));
    expect(launches, isEmpty);
    await tester.tap(find.text(pages.first.lines.last));
    await tester.pump();
    expect(launches, isEmpty);
    final drag = await tester.startGesture(
      tester.getTopLeft(find.text(label)) + const Offset(1, 5),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveTo(tester.getBottomRight(find.text(pages.first.lines.last)));
    await drag.up();
    await tester.pump();
    expect(launches, isEmpty);
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    expect(launches.single.arguments['url'], url);
    expect(launches.single.arguments['useWebView'], isFalse);
  });

  testWidgets('the instance overview shows counts and copies its address', (
    tester,
  ) async {
    const botUrl = 'https://example.com/instance-bot';
    var resourceReads = 0;
    final model = AppModel(
      store: MemoryVaultStore(),
      hostedUrl: () async => null,
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/instance/resources/public');
        expect(request.headers['x-auth-token'], isNull);
        resourceReads++;
        return http.Response(
          jsonEncode({
            'range_start': '2026-12-06T00:00:00Z',
            'range_end': '2026-12-13T00:00:00Z',
            'instance_load': [
              {
                'timestamp': '2026-12-11T08:00:00Z',
                'cpu_percent': 18.5,
                'ram_percent': 37,
              },
            ],
            'device_activity': [
              {
                'timestamp': '2026-12-11T08:00:00Z',
                'requests': 120,
                'bytes': 2400,
                'data_pipe_bytes': 1800,
              },
            ],
          }),
          200,
        );
      }),
    );
    await model.load();
    addTearDown(model.dispose);
    useLocalAccount(model.vault);
    model.vault.instances.add(
      InstanceRecord(url: devInstanceUrl, active: true, token: 'jwt'),
    );
    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      version: '1.6.0',
      users: 12,
      units: 34,
      repos: 56,
      unitIos: 80,
      links: 17,
      email: 'contact@example.com',
      telegramContact: '@instance_owner',
      license: 'AGPL-3.0',
      telegram: true,
      telegramBot: botUrl,
      federation: true,
      testsStatus: 'Success',
      testsPercent: 95,
    );
    model.peers[devInstanceUrl] = const PeerHead(
      uuid: 'peer-1',
      url: devInstanceUrl,
      trust: 'Trust',
      lastPing: 25,
      collectionStatus: 'Success',
      consecutiveSuccessCount: 5,
    );
    final launches = <MethodCall>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      launches.add(call);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: InstancePage(url: devInstanceUrl)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Обзор инстанса'), findsNothing);
    expect(find.text(devInstanceUrl), findsNothing);
    expect(find.textContaining('v1.6.0'), findsOneWidget);
    expect(find.text('Контактная информация'), findsOneWidget);
    expect(find.text('contact@example.com'), findsOneWidget);
    expect(find.text('@instance_owner'), findsOneWidget);
    expect(find.text('AGPL-3.0'), findsNothing);
    final statistics = find.byKey(
      const ValueKey('instance-overview-statistics'),
    );
    Rect? previous;
    for (final (id, label, value) in [
      ('repositories', 'Публичные репозитории', '56 шт.'),
      ('devices', 'Публичные аппараты', '34 шт.'),
      ('connections', 'Связи', '50 %'),
      ('users', 'Пользователи', '12 шт.'),
    ]) {
      final tile = find.byKey(ValueKey('instance-overview-stat-$id'));
      expect(
        find.descendant(of: tile, matching: find.text(label)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text(value)),
        findsOneWidget,
      );
      final position = tester.getRect(tile);
      if (previous != null) {
        expect(position.left, greaterThan(previous.left));
        expect(position.top, previous.top);
      }
      previous = position;
    }
    final flags = find.byKey(const ValueKey('instance-overview-flags'));
    expect(
      tester.getRect(flags).top,
      greaterThan(tester.getRect(statistics).bottom),
    );
    expect(find.bySemanticsLabel('Федерация: Включено'), findsOneWidget);
    for (final (id, label, value) in [
      ('tests', 'Интеграционные тесты', '95%'),
      ('ping', 'Пинг', '25 мс'),
      ('poll-successes', 'Успешные опросы подряд', '5'),
      ('poll-status', 'Статус опроса', 'Успешно'),
    ]) {
      final card = find.byKey(ValueKey('instance-overview-$id'));
      expect(
        find.descendant(of: card, matching: find.text(label)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text(value)),
        findsOneWidget,
      );
    }
    expect(
      find.widgetWithText(WorkspaceStatusText, 'Пройдены'),
      findsOneWidget,
    );
    expect(find.widgetWithText(WorkspaceStatusText, 'Успешно'), findsOneWidget);
    expect(find.byType(WorkspaceStatus), findsNothing);
    model.portraits[devInstanceUrl] = model.portraits[devInstanceUrl]!.copyWith(
      federation: false,
    );
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Федерация: Выключено'), findsOneWidget);
    for (final id in ['ping', 'poll-successes', 'poll-status']) {
      expect(find.byKey(ValueKey('instance-overview-$id')), findsNothing);
    }
    expect(find.text('Интеграционные тесты'), findsOneWidget);
    expect(resourceReads, 1);
    final charts = tester.widget<InstanceOverviewCharts>(
      find.byType(InstanceOverviewCharts),
    );
    expect(charts.resources.instanceLoad.single.cpuPercent, 18.5);
    expect(charts.resources.instanceLoad.single.networkWidthPercent, isNull);
    expect(charts.resources.deviceActivity.single.requests, 120);
    expect(charts.resources.deviceActivity.single.dataPipeBytes, 1800);

    final copy = find.bySemanticsLabel('Скопировать адрес');
    final site = find.byKey(const ValueKey('instance-site'));
    expect(copy, findsOneWidget);
    expect(site, findsOneWidget);
    expect(find.text(devInstanceUrl), findsNothing);
    expect(tester.getRect(copy).left, greaterThan(tester.getRect(site).right));
    expect(
      tester.getRect(copy).center.dy,
      closeTo(tester.getRect(site).center.dy, 1),
    );
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(clipboard, originOf(devInstanceUrl));
    expect(find.text('Адрес скопирован'), findsOneWidget);
    expect(launches, isEmpty);
    await tester.tap(site);
    await tester.pumpAndSettle();
    expect(launches.single.arguments['url'], originOf(devInstanceUrl));

    expect(find.bySemanticsLabel('Телеграм бот'), findsOneWidget);
    expect(find.bySemanticsLabel('Войти в аккаунт'), findsNothing);
    expect(find.byKey(const ValueKey('instance-favorite')), findsOneWidget);
    expect(find.text('Управление инстансом'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
