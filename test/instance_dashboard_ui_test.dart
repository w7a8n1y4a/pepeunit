import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_chrome.dart';
import 'package:pepeunit_client/features/dashboards/monitoring_panels.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/workspace/app_shell.dart';
import 'package:pepeunit_client/instances/instance.dart';

import 'support/local_account.dart';

const _backend = [
  'http_requests_total',
  'http_requests_status',
  'http_mean_duration',
  'http_p95',
  'mqtt_messages',
  'mqtt_forwards',
  'mqtt_forward_percentiles',
  'mqtt_mean_duration',
];

const _dockerStats = [
  'docker_cpu',
  'docker_memory',
  'docker_network_received',
  'docker_network_sent',
  'docker_disk_read',
  'docker_disk_write',
];

const _dockerHeatmaps = [
  'docker_cpu_heatmap',
  'docker_memory_heatmap',
  'docker_network_heatmap',
  'docker_disk_heatmap',
];

const _emqx = [
  'emqx_connections',
  'emqx_topics',
  'emqx_subscriptions',
  'emqx_sent_total',
  'emqx_received_total',
  'emqx_retained',
  'emqx_dropped_total',
];

Map<String, Object?> _metric(
  String id,
  String group, {
  String kind = 'series',
  String unit = 'count',
  List<num> values = const [326726],
}) => {
  'id': id,
  'title': id,
  'group': group,
  'kind': kind,
  'unit': unit,
  'series': [
    {
      'name': 'GET /units',
      'points': [
        for (final (index, value) in values.indexed)
          {
            'timestamp': DateTime.utc(
              2026,
              12,
              12,
              10,
              index,
            ).toIso8601String(),
            'value': value,
          },
      ],
    },
  ],
};

void main() {
  testWidgets('monitoring lays out the active group and refreshes that group', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1920, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final requests = <Map<String, String>>[];
    final api = PepeunitApi(
      'https://instance.example',
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/instance/dashboard');
        final query = request.url.queryParameters;
        requests.add(query);
        final metrics = switch (query['group']) {
          'backend' => [
            for (final id in [..._backend, 'http_under_100ms', 'http_p50'])
              _metric(
                id,
                'backend',
                unit: id == 'http_mean_duration' ? 'seconds' : 'count',
                values: id == 'http_mean_duration'
                    ? const [0.002, 0.004, 0.006, 0.008]
                    : const [1, 2, 3],
              ),
          ],
          'docker' => [
            for (final id in _dockerStats) _metric(id, 'docker', kind: 'stat'),
            for (final id in _dockerHeatmaps)
              _metric(id, 'docker', kind: 'heatmap', values: const [10, 20]),
          ],
          'emqx' => [
            for (final id in _emqx) _metric(id, 'emqx', kind: 'stat'),
            _metric('emqx_message_rate', 'emqx', values: const [10, 20]),
            _metric('emqx_traffic', 'emqx'),
          ],
          _ => throw StateError('Expected the active monitoring group'),
        };
        return http.Response(
          jsonEncode({
            'status': {'prometheus': true},
            'metrics': metrics,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(api.close);
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    useLocalAccount(model.vault);
    model.vault.language = 'en';
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 'token',
        role: 'Admin',
        active: true,
      ),
    );
    final router = GoRouter(
      initialLocation: '/peers/instance',
      routes: [
        GoRoute(
          path: '/peers/instance',
          builder: (_, _) => const InstancePage(
            url: devInstanceUrl,
            initialSection: 'dashboard',
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) => WorkspaceShell(router: router, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests.single, {'window': '1h', 'group': 'backend'});
    Finder panel(String id) => find.byKey(ValueKey(id));
    final range = find.text('Range · 1 h');
    final emqxTab = find.text('EMQX');
    final toolbar = find.byKey(const ValueKey('instance-monitoring-toolbar'));
    final timing = find.byType(DashboardTimingControls);
    expect(tester.getCenter(range).dy, tester.getCenter(emqxTab).dy);
    expect(
      tester.getRect(range).left,
      greaterThan(tester.getRect(emqxTab).right),
    );
    void expectTimingAtRight() => expect(
      tester.getRect(toolbar).right - tester.getRect(timing).right,
      closeTo(8, .1),
    );
    expectTimingAtRight();
    final pinnedToolbar = tester.getRect(toolbar);
    expect(find.byType(MonitoringPanel).evaluate().length, lessThan(8));
    expect(panel('http_p50'), findsNothing);
    final first = tester.getRect(panel(_backend[0]));
    final second = tester.getRect(panel(_backend[1]));
    expect(first.top, lessThan(second.top));
    expect(first.width, second.width);
    final firstChart = tester.widget<MonitoringPanel>(panel(_backend[0]));
    final controls = tester.widget(toolbar);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(requests.length, 2);
    expect(tester.widget(panel(_backend[0])), same(firstChart));
    expect(tester.widget(toolbar), same(controls));
    final scroll = tester
        .widget<CustomScrollView>(
          find.byKey(const ValueKey('instance-dashboard-scroll')),
        )
        .controller!;
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.jumpTo(500);
    await tester.pumpAndSettle();
    expect(tester.getRect(toolbar), pinnedToolbar);
    final average = panel('http_mean_duration');
    final medianTitle = find.descendant(
      of: average,
      matching: find.text('Median'),
    );
    expect(
      tester.getRect(medianTitle).left,
      greaterThan(tester.getRect(average).center.dx),
    );
    expect(
      find.descendant(of: average, matching: find.text('5 ms')),
      findsOneWidget,
    );
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    final scrollbar = find.byKey(const ValueKey('instance-content-scrollbar'));
    final bar = tester.getRect(scrollbar);
    // The outer scrollbar paints over the page and its nested side scrollbar.
    final scrollbarPaint = find
        .descendant(
          of: scrollbar,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.foregroundPainter is ScrollbarPainter,
          ),
        )
        .first;
    final painter =
        tester.widget<CustomPaint>(scrollbarPaint).foregroundPainter!
            as ScrollbarPainter;
    final railBottom = Offset(bar.width - 5, bar.height - 2);
    expect(bar.right, 1920);
    expect(
      painter.hitTestInteractive(railBottom, PointerDeviceKind.mouse),
      isTrue,
    );
    final portrait = find.byKey(const ValueKey('instance-portrait'));
    final avatarPoint = tester.getCenter(portrait);
    for (final point in [
      const Offset(36, 380),
      avatarPoint,
      const Offset(1880, 380),
    ]) {
      await tester.sendEventToBinding(
        PointerScrollEvent(position: point, scrollDelta: const Offset(0, 90)),
      );
      await tester.pumpAndSettle();
      expect(scroll.offset, 90);
      expect(tester.getCenter(portrait), avatarPoint);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
    }
    await tester.binding.setSurfaceSize(const Size(1920, 430));
    await tester.pumpAndSettle();
    final shortAvatar = tester.getCenter(portrait);
    for (final point in [const Offset(36, 240), shortAvatar]) {
      await tester.sendEventToBinding(
        PointerScrollEvent(position: point, scrollDelta: const Offset(0, 90)),
      );
      await tester.pumpAndSettle();
      expect(scroll.offset, 90);
      expect(tester.getCenter(portrait), shortAvatar);
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
    }
    await tester.binding.setSurfaceSize(const Size(1920, 900));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      Offset(bar.right - 5, bar.top + 35),
      const Offset(0, 170),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.getRect(panel(_backend.last)).bottom, lessThanOrEqualTo(900));
    expect(tester.getRect(toolbar), pinnedToolbar);
    expect(
      painter.hitTestOnlyThumbInteractive(railBottom, PointerDeviceKind.mouse),
      isTrue,
    );

    await tester.tap(range);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 min'));
    await tester.pumpAndSettle();
    expect(requests.last, {'window': '5m', 'group': 'backend'});

    await tester.tap(find.text('Docker'));
    await tester.pumpAndSettle();
    expect(requests.last, {'window': '5m', 'group': 'docker'});
    expect(panel(_dockerHeatmaps.first), findsOneWidget);
    expect(
      tester.getRect(panel(_dockerStats[0])).top,
      tester.getRect(panel(_dockerStats[3])).top,
    );
    expect(
      tester.getRect(panel(_dockerStats[4])).top,
      tester.getRect(panel(_dockerStats[5])).top,
    );
    expect(
      tester.getRect(panel(_dockerStats.last)).bottom,
      lessThan(tester.getRect(panel(_dockerHeatmaps.first)).top),
    );

    await tester.tap(find.text('EMQX'));
    await tester.pumpAndSettle();
    expect(requests.last, {'window': '5m', 'group': 'emqx'});
    expect(find.byType(MonitoringPanel), findsOneWidget);
    expect(find.text('326 k'), findsNWidgets(7));
    final rows = [for (final id in _emqx) tester.getRect(panel(id)).top];
    expect(rows.take(3).toSet(), hasLength(1));
    expect(rows.skip(3).toSet(), hasLength(1));
    expect(rows.toSet(), hasLength(2));

    final before = requests.length;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(requests.length, before + 1);
    expect(requests.last, {'window': '5m', 'group': 'emqx'});
    await tester.tap(find.text('5 s'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    expect(requests.length, before + 1);

    await tester.binding.setSurfaceSize(const Size(375, 760));
    await tester.pumpAndSettle();
    expect(tester.getRect(scrollbar).right, 375);
    expect(tester.widget<RawScrollbar>(scrollbar).controller, scroll);
    final sections = find.byKey(const ValueKey('instance-sections'));
    final detailTitle = find.descendant(
      of: find.byKey(const ValueKey('instance-dashboard-scroll')),
      matching: find.text(instanceHost(devInstanceUrl)),
    );
    final compactRows = [for (final id in _emqx) tester.getRect(panel(id)).top];
    expect(compactRows.take(3).toSet(), hasLength(1));
    expect(compactRows.skip(3).toSet(), hasLength(1));
    final mobileRange = find.byTooltip('Range');
    final mobileRefresh = find.byTooltip('Refresh');
    final mobileInterval = find.byTooltip('Refresh interval');
    final rangeBounds = tester.getRect(mobileRange);
    final refreshBounds = tester.getRect(mobileRefresh);
    final intervalBounds = tester.getRect(mobileInterval);
    expect(find.text('Range · 5 min'), findsNothing);
    expect(find.text('5 min').hitTestable(), findsOneWidget);
    expect(rangeBounds.top, greaterThan(tester.getRect(emqxTab).bottom));
    expect(rangeBounds.left - tester.getRect(toolbar).left, closeTo(8, .1));
    expect(rangeBounds.center.dy, refreshBounds.center.dy);
    expect(refreshBounds.center.dy, intervalBounds.center.dy);
    expect(rangeBounds.right, lessThan(refreshBounds.left));
    expectTimingAtRight();
    final mobileReads = requests.length;
    await tester.tap(mobileRefresh);
    await tester.pumpAndSettle();
    expect(requests.length, mobileReads + 1);
    expect(requests.last, {'window': '5m', 'group': 'emqx'});
    await tester.tap(find.text('Backend'));
    await tester.pumpAndSettle();
    expect(detailTitle.hitTestable(), findsOneWidget);
    final initialToolbar = tester.getTopLeft(toolbar).dy;
    await tester.drag(sections, const Offset(0, -140));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(detailTitle.hitTestable(), findsNothing);
    expect(tester.getTopLeft(toolbar).dy, lessThan(initialToolbar));
    scroll.jumpTo(720);
    await tester.pumpAndSettle();
    final compactAverage = tester.getRect(average);
    expect(
      tester.getRect(medianTitle).top,
      greaterThan(compactAverage.center.dy),
    );
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    model.target!.role = 'Owner';
    model.notifyListeners();
    await tester.pumpAndSettle();
    final tabBounds = [
      for (final tab in ['Backend', 'Docker', 'EMQX', 'Logs', 'Limits'])
        tester.getRect(find.text(tab)),
    ];
    expect(tabBounds.map((bounds) => bounds.center.dy).toSet(), hasLength(1));
    // The test font is wider than the bundled font. All tabs remain reachable.
    await tester.drag(find.text('Docker'), const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(find.text('Limits').hitTestable(), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(375, 520));
    await tester.pumpAndSettle();
    await tester.tap(sections);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Commands'));
    await tester.pumpAndSettle();
    expect(find.text('Instance commands'), findsOneWidget);
    expect(sections.hitTestable(), findsOneWidget);
    await tester.drag(sections, const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(sections.hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
