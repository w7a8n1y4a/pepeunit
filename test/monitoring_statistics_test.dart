import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';

void main() {
  testWidgets('statistics sorting survives a chart leaving the viewport', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final now = DateTime.utc(2026, 12, 12);
    final series = [
      for (final (name, value) in [
        ('GET /charlie', 11),
        ('GET /beta', 200),
        ('GET /alpha', 9),
      ])
        DashboardSeries(
          unitIoUuid: name,
          name: name,
          points: [DashboardPoint(time: now, value: value)],
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            controller: scroll,
            slivers: [
              SliverList.builder(
                itemCount: 4,
                itemBuilder: (_, index) => index == 0
                    ? SizedBox(
                        height: 220,
                        child: PanelVisualization(
                          key: const PageStorageKey('statistics-test-chart'),
                          type: 'timeseries',
                          series: series,
                          language: 'en',
                          showSource: true,
                          statisticsTable: true,
                        ),
                      )
                    : const SizedBox(height: 600),
              ),
            ],
          ),
        ),
      ),
    );
    double row(String name) => tester.getTopLeft(find.text('GET /$name')).dy;
    void expectOrder(String first, String second, String third) {
      expect(row(first), lessThan(row(second)));
      expect(row(second), lessThan(row(third)));
    }

    final plot = find
        .descendant(
          of: find.byType(PanelVisualization),
          matching: find.byWidgetPredicate(
            (widget) => widget is CustomPaint && widget.painter != null,
          ),
        )
        .first;
    final paint = tester.widget<CustomPaint>(plot);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(plot));
    await tester.pump();
    expect(tester.widget<CustomPaint>(plot), same(paint));
    await mouse.removePointer();

    await tester.tap(find.text('Series'));
    await tester.pumpAndSettle();
    expectOrder('alpha', 'beta', 'charlie');
    await tester.tap(find.text('Series'));
    await tester.pumpAndSettle();
    expectOrder('charlie', 'beta', 'alpha');

    await tester.tap(find.text('Max'));
    await tester.pumpAndSettle();
    expectOrder('beta', 'charlie', 'alpha');
    await tester.tap(find.text('Max'));
    await tester.pumpAndSettle();
    expectOrder('alpha', 'charlie', 'beta');

    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.byType(PanelVisualization, skipOffstage: false), findsNothing);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expectOrder('alpha', 'charlie', 'beta');
  });
}
