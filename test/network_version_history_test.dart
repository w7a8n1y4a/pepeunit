import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/home/network_version_history.dart';
import 'package:pepeunit_client/instances/dashboard.dart';

void main() {
  testWidgets(
    'daily version history preserves gaps with larger text on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(380, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.25)),
            child: child!,
          ),
          home: Scaffold(
            body: NetworkVersionHistory(
              language: 'ru',
              history: [
                NetworkVersionDay(
                  date: DateTime.utc(2026, 12, 3),
                  counts: const {'1.6.0': 3},
                ),
                NetworkVersionDay(
                  date: DateTime.utc(2026, 12, 1),
                  counts: const {'1.6.0': 2, '1.5.9': 3},
                ),
              ],
            ),
          ),
        ),
      );

      const firstMessage = '01.12.2026 UTC\nВсего 5\n1.6.0 · 2\n1.5.9 · 3';
      final first = find.byTooltip(firstMessage);
      final third = find.byTooltip('03.12.2026 UTC\nВсего 3\n1.6.0 · 3');
      expect(find.byType(Tooltip), findsNWidgets(2));
      expect(find.text('02.12'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('1.5.9'), findsOneWidget);
      expect(tester.widget<Text>(find.text('5')).style?.fontSize, 13);
      expect(tester.widget<Text>(find.text('1.5.9')).style?.fontSize, 14);
      expect(
        tester.getCenter(third).dx - tester.getCenter(first).dx,
        closeTo(2 * tester.getSize(first).width, .01),
      );

      await tester.tap(first);
      await tester.pumpAndSettle();

      expect(find.text(firstMessage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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
