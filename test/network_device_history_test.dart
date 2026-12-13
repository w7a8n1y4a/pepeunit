import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/home/network_device_history.dart';
import 'package:pepeunit_client/instances/dashboard.dart';

void main() {
  testWidgets('hours stay distinct and older bars load on horizontal scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final latest = DateTime.utc(2026, 12, 13, 23);
    await tester.pumpWidget(
      _chart([
        for (var offset = 0; offset < 2160; offset++)
          if (offset != 1)
            NetworkDeviceHour(
              timestamp: latest.subtract(Duration(hours: offset)),
              count: offset,
            ),
      ], now: latest),
    );

    const latestMessage = '12/13/2026 23:00 UTC\nDevices · 0';
    final newest = find.byTooltip(latestMessage);
    final previous = find.byTooltip('12/13/2026 21:00 UTC\nDevices · 2');
    final bars = find.byType(ListView);
    expect(find.byTooltip('12/13/2026 22:00 UTC\nDevices · 1'), findsNothing);
    expect(find.byType(Tooltip).evaluate().length, lessThan(50));
    expect(
      tester.getCenter(newest).dx - tester.getCenter(previous).dx,
      closeTo(tester.getSize(newest).width * 2, .01),
    );

    await tester.tap(newest);
    await tester.pumpAndSettle();
    expect(find.text(latestMessage), findsOneWidget);

    await tester.drag(bars, const Offset(220, 0));
    await tester.pumpAndSettle();
    final controller = tester.widget<ListView>(bars).controller!;
    expect(controller.offset, greaterThan(0));
    expect(find.byType(Tooltip).evaluate().length, lessThan(50));

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      find.byTooltip('09/15/2026 00:00 UTC\nDevices · 2159'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('sparse data keeps a day of space and new hours enter at right', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final hour = DateTime.utc(2026, 12, 13, 12);
    final early = NetworkDeviceHour(
      timestamp: hour.subtract(const Duration(hours: 2)),
      count: 9,
    );
    await tester.pumpWidget(_chart([early], now: hour));

    final bars = find.byType(ListView);
    final list = tester.widget<ListView>(bars);
    final slot = list.itemExtent!;
    final previous = find.byTooltip('12/13/2026 10:00 UTC\nDevices · 9');
    final prior = tester.getCenter(previous).dx;
    expect(list.childrenDelegate.estimatedChildCount, 24);
    expect(list.controller!.position.maxScrollExtent, closeTo(0, .01));
    expect(find.text('12/13\n12:00'), findsOneWidget);
    expect(find.byType(Tooltip), findsOneWidget);

    final last = NetworkDeviceHour(timestamp: hour, count: 8);
    await tester.pumpWidget(_chart([early, last], now: hour));
    final current = find.byTooltip('12/13/2026 12:00 UTC\nDevices · 8');
    final rightmost = tester.getCenter(current).dx;
    expect(rightmost - prior, closeTo(2 * slot, .01));
    expect(tester.getCenter(previous).dx, closeTo(prior, .01));

    final nextHour = hour.add(const Duration(hours: 1));
    await tester.pumpWidget(
      _chart([
        early,
        last,
        NetworkDeviceHour(timestamp: nextHour, count: 7),
      ], now: nextHour),
    );
    final next = find.byTooltip('12/13/2026 13:00 UTC\nDevices · 7');
    expect(tester.getCenter(next).dx, closeTo(rightmost, .01));
    expect(tester.getCenter(current).dx, closeTo(rightmost - slot, .01));
    expect(find.byType(Tooltip), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable and empty histories have distinct states', (
    tester,
  ) async {
    await tester.pumpWidget(_chart(null));
    expect(find.text('Device history unavailable'), findsOneWidget);

    await tester.pumpWidget(_chart(const []));
    expect(find.text('No device history yet'), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
  });
}

Widget _chart(List<NetworkDeviceHour>? history, {DateTime? now}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.25)),
    child: child!,
  ),
  home: Scaffold(
    body: NetworkDeviceHistory(language: 'en', history: history, now: now),
  ),
);
