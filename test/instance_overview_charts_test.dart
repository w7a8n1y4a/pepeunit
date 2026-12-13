import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';
import 'package:pepeunit_client/features/network/instance_overview_charts.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/features/workspace/statistics_strip.dart';
import 'package:pepeunit_client/instances/overview_resources.dart';

void main() {
  testWidgets('mobile overview shows measured usage and hourly MQTT rates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final start = DateTime.utc(2026, 12, 10);
    final gap = start.add(const Duration(hours: 1));
    final latest = start.add(const Duration(hours: 2));
    final rangeEnd = latest.add(const Duration(hours: 48));
    final rangeStart = rangeEnd.subtract(const Duration(days: 7));
    await tester.pumpWidget(
      _charts(
        InstanceOverviewResources(
          rangeStart: rangeStart,
          rangeEnd: rangeEnd,
          instanceLoad: [
            InstanceLoadHour(
              timestamp: latest,
              cpuPercent: 35,
              networkWidthPercent: 125,
            ),
            InstanceLoadHour(
              timestamp: start,
              cpuPercent: 20,
              ramPercent: 27,
              networkWidthPercent: 80,
            ),
          ],
          deviceActivity: [
            InstanceDeviceActivityHour(
              timestamp: start,
              requests: 7200,
              bytes: 250,
              dataPipeBytes: 34,
            ),
            InstanceDeviceActivityHour(
              timestamp: latest,
              requests: 1,
              bytes: 150,
              dataPipeBytes: 12,
            ),
            InstanceDeviceActivityHour(
              timestamp: latest.add(const Duration(hours: 1)),
              requests: 0,
              bytes: 0,
              dataPipeBytes: 0,
            ),
          ],
        ),
      ),
    );

    final graphs = find.byType(PanelVisualization);
    final plots = tester.widgetList<PanelVisualization>(graphs);
    final strip = find.byType(WorkspaceStatisticsStrip);
    final tiles = tester.widget<WorkspaceStatisticsStrip>(strip).tiles;
    expect(tiles.map((tile) => tile.id), [
      'cpu',
      'ram',
      'network',
      'postgres',
      'clickhouse',
    ]);
    expect(tiles.map((tile) => tile.value), ['35 %', '—', '125 %', '—', '—']);
    expect(tiles.map((tile) => tile.color).toSet(), hasLength(5));
    expect(
      tester.getRect(strip).bottom,
      lessThan(tester.getRect(graphs.first).top),
    );
    final resourceTable = find.byType(Table);
    expect(resourceTable, findsOneWidget);
    final resourcePlotBounds = tester.getRect(graphs.first);
    final tableBounds = tester.getRect(resourceTable);
    expect(resourcePlotBounds.left, tableBounds.left);
    expect(resourcePlotBounds.width, tableBounds.width);
    expect(resourcePlotBounds.bottom, lessThan(tableBounds.top));
    expect(tester.getSize(graphs.last).width, resourcePlotBounds.width);

    expect(plots.length, 2);
    final load = plots.first;
    expect(load.maximum, 130);
    expect(load.start, rangeStart);
    expect(load.end, rangeEnd);
    expect(load.showLegend, isFalse);
    expect(load.showSource, isTrue);
    expect(load.series.map((series) => series.unit), everyElement('%'));
    expect(load.series.first.points.map((point) => point.value), [
      20,
      null,
      35,
    ]);
    expect(load.series.first.points[1].time, gap);
    expect(load.series.last.points.map((point) => point.value), [100, 100]);
    expect(find.text('Instance resources'), findsOneWidget);
    for (final header in ['Metric', 'Min', 'Last', 'Max']) {
      expect(
        find.descendant(of: resourceTable, matching: find.text(header)),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: resourceTable, matching: find.text('125 %')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: resourceTable, matching: find.text('35 %')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: resourceTable, matching: find.text('27 %')),
      findsNWidgets(3),
    );
    expect(
      find.descendant(of: graphs.first, matching: find.text('CPU')),
      findsNothing,
    );
    expect(find.text('-25 %'), findsNothing);

    final io = plots.last;
    expect(io.showLegend, isFalse);
    expect(io.showSource, isTrue);
    expect(io.series.single.unit, 'msg/s');
    expect(io.series.single.points.map((point) => point.value), [
      2,
      null,
      1 / 3600,
      0,
    ]);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide overview has a resource table and full-width I/O plot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final start = DateTime.utc(2026, 12, 4);
    await tester.pumpWidget(
      _charts(
        InstanceOverviewResources(
          rangeStart: start,
          rangeEnd: DateTime.utc(2026, 12, 11),
          instanceLoad: [InstanceLoadHour(timestamp: start, ramPercent: 20)],
          deviceActivity: [
            InstanceDeviceActivityHour(
              timestamp: start,
              requests: 0,
              bytes: 0,
              dataPipeBytes: 0,
            ),
          ],
        ),
      ),
    );

    final sections = find.byType(DetailSection);
    expect(tester.getSize(sections.first).width, 900);
    expect(tester.getSize(sections.last).width, 900);
    expect(
      tester.getRect(sections.first).bottom,
      lessThan(tester.getRect(sections.last).top),
    );
    final graphs = find.byType(PanelVisualization);
    final resourceTable = find.byType(Table);
    expect(resourceTable, findsOneWidget);
    final resourcePlotBounds = tester.getRect(graphs.first);
    final tableBounds = tester.getRect(resourceTable);
    expect(resourcePlotBounds.right, lessThan(tableBounds.left));
    expect(resourcePlotBounds.bottom, greaterThan(tableBounds.top));
    final activityPlotBounds = tester.getRect(graphs.last);
    expect(activityPlotBounds.left, resourcePlotBounds.left);
    expect(activityPlotBounds.right, closeTo(tableBounds.right, 0.01));
    expect(
      find.descendant(of: graphs.last, matching: find.byType(VerticalDivider)),
      findsNothing,
    );
    final strip = find.byType(WorkspaceStatisticsStrip);
    final tiles = tester.widget<WorkspaceStatisticsStrip>(strip).tiles;
    final bounds = [
      for (final tile in tiles)
        tester.getRect(
          find.byKey(ValueKey('instance-resource-stat-${tile.id}')),
        ),
    ];
    expect(bounds.map((rect) => rect.top).toSet(), hasLength(1));
    expect(bounds.first.left, activityPlotBounds.left);
    expect(bounds.last.right, closeTo(activityPlotBounds.right, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing resource series still leaves instance I/O usable', (
    tester,
  ) async {
    await tester.pumpWidget(
      _charts(
        InstanceOverviewResources(
          rangeStart: DateTime.utc(2026, 12, 4),
          rangeEnd: DateTime.utc(2026, 12, 11),
          instanceLoad: const [],
          deviceActivity: [
            InstanceDeviceActivityHour(
              timestamp: DateTime.utc(2026, 12, 10),
              requests: 0,
              bytes: 0,
              dataPipeBytes: 0,
            ),
          ],
        ),
      ),
    );

    expect(find.text('No data in this range'), findsOneWidget);
    expect(find.byType(PanelVisualization), findsOneWidget);
  });

  testWidgets('empty charts keep the resource table with unavailable values', (
    tester,
  ) async {
    await tester.pumpWidget(
      _charts(
        InstanceOverviewResources(
          rangeStart: DateTime.utc(2026, 12, 4),
          rangeEnd: DateTime.utc(2026, 12, 11),
          instanceLoad: const [],
          deviceActivity: const [],
        ),
      ),
    );

    expect(find.text('No data in this range'), findsNWidgets(2));
    final resourceTable = find.byType(Table);
    expect(resourceTable, findsOneWidget);
    expect(
      find.descendant(of: resourceTable, matching: find.text('—')),
      findsNWidgets(15),
    );
    final strip = find.byType(WorkspaceStatisticsStrip);
    expect(
      find.descendant(of: strip, matching: find.text('—')),
      findsNWidgets(5),
    );
    expect(
      find.descendant(of: resourceTable, matching: find.text('RAM')),
      findsOneWidget,
    );
  });
}

Widget _charts(InstanceOverviewResources resources) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.25)),
    child: child!,
  ),
  home: Scaffold(
    body: SingleChildScrollView(
      child: InstanceOverviewCharts(language: 'en', resources: resources),
    ),
  ),
);
