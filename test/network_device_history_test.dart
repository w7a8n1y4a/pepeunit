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
      ]),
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

Widget _chart(List<NetworkDeviceHour>? history) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.25)),
    child: child!,
  ),
  home: Scaffold(
    body: NetworkDeviceHistory(language: 'en', history: history),
  ),
);
