import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/network/network_version_history.dart';
import 'package:pepeunit_client/instances/dashboard.dart';

void main() {
  testWidgets(
    'daily version history preserves gaps with larger text on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(380, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final history = [
        NetworkVersionDay(
          date: DateTime.utc(2026, 12, 3),
          counts: const {'1.6.0': 3},
        ),
        NetworkVersionDay(
          date: DateTime.utc(2026, 12, 1),
          counts: const {'1.6.0': 2, '1.5.9': 3},
        ),
      ];
      await tester.pumpWidget(_chart(history, DateTime.utc(2026, 12, 3, 22)));

      const firstMessage = '01.12.2026 UTC\nВсего 5\n1.6.0 · 2\n1.5.9 · 3';
      final first = find.byTooltip(firstMessage);
      final third = find.byTooltip('03.12.2026 UTC\nВсего 3\n1.6.0 · 3');
      expect(find.byType(Tooltip), findsNWidgets(2));
      expect(find.text('03.12'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('1.5.9'), findsOneWidget);
      expect(tester.widget<Text>(find.text('5')).style?.fontSize, 13);
      expect(tester.widget<Text>(find.text('1.5.9')).style?.fontSize, 14);
      final slot = tester.getSize(third).width;
      final rightmost = tester.getCenter(third).dx;
      expect(slot, lessThan(5));
      expect(rightmost, greaterThan(350));
      expect(rightmost - tester.getCenter(first).dx, closeTo(2 * slot, .01));

      await tester.tap(first);
      await tester.pumpAndSettle();

      expect(find.text(firstMessage), findsOneWidget);

      // A new UTC day moves the earlier data left within the same window.
      final updated = [
        ...history,
        NetworkVersionDay(
          date: DateTime.utc(2026, 12, 4),
          counts: const {'1.6.0': 4},
        ),
      ];
      await tester.pumpWidget(_chart(updated, DateTime.utc(2026, 12, 4)));
      final fourth = find.byTooltip('04.12.2026 UTC\nВсего 4\n1.6.0 · 4');
      expect(tester.getCenter(third).dx, closeTo(rightmost - slot, .01));
      expect(tester.getCenter(fourth).dx, closeTo(rightmost, .01));

      // If that day's measurement hasn't arrived yet, its slot stays empty.
      await tester.pumpWidget(_chart(updated, DateTime.utc(2026, 12, 5)));
      expect(find.text('05.12'), findsOneWidget);
      expect(find.byType(Tooltip), findsNWidgets(3));
      expect(tester.getCenter(fourth).dx, closeTo(rightmost - slot, .01));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a measured zero retains its day while an absent day is blank', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 3);
    await tester.pumpWidget(
      _chart([NetworkVersionDay(date: now, counts: const {})], now),
    );
    expect(find.byTooltip('03.12.2026 UTC\nВсего 0'), findsOneWidget);
    expect(find.byType(Tooltip), findsOneWidget);
    expect(find.text('История версий пока пуста'), findsNothing);
  });

  testWidgets('unavailable history is distinct from empty history', (
    tester,
  ) async {
    for (final (history, message) in [
      (null, 'Version history unavailable'),
      (const <NetworkVersionDay>[], 'No version history yet'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NetworkVersionHistory(language: 'en', history: history),
          ),
        ),
      );
      expect(find.text(message), findsOneWidget);
      expect(find.byType(Tooltip), findsNothing);
    }
  });
}

Widget _chart(List<NetworkVersionDay> history, DateTime now) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.25)),
    child: child!,
  ),
  home: Scaffold(
    body: NetworkVersionHistory(language: 'ru', history: history, now: now),
  ),
);
