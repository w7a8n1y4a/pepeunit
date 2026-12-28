import 'package:flutter_test/flutter_test.dart';

const losslessWebpAvatar =
    'UklGRioAAABXRUJQVlA4TB4AAAAvC8ACAA/wlp8TNb/Gcv5DCwKBBCF/m/FGiOh/5AI=';

/// Let the engine finish decoding between frames while the busy indicator runs.
Future<void> waitForAvatar(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump();
    if (ready()) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  fail('Avatar processing timed out');
}
