import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/units/unit_facts.dart';
import 'package:pepeunit_client/units/unit.dart';

void main() {
  final unit = Unit.fromJson({
    'uuid': 'relay',
    'target_branch': 'main',
    'current_tag_name': 'v1',
    'selected_tag_name': 'v2',
    'target_firmware_asset': 'wifi-relay-esp32s3.bin',
    'firmware_update_status': 'Success',
    'unit_state': {
      'memory': {'ram_free': 24576, 'ram_size': 40960},
      'network': {'ip': '192.0.2.2'},
    },
  });

  Future<void> openOverview(
    WidgetTester tester, {
    bool documents = false,
    Unit? subject,
    String language = 'en',
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: UnitFacts(
            unit: subject ?? unit,
            language: language,
            algorithm: documents ? 'Send `true` to switch the relay on.' : null,
            schema: documents ? Uri.https('example.org', 'wiring.png') : null,
          ),
        ),
      ),
    ),
  );

  testWidgets('overview translates firmware errors and copies the diagnostic', (
    tester,
  ) async {
    const error = 'Firmware update was not confirmed within 2m0s';
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await openOverview(
      tester,
      subject: Unit.fromJson({
        'uuid': 'relay',
        'firmware_update_status': 'Error',
        'firmware_update_error': error,
      }),
      language: 'ru',
    );

    expect(
      find.text('Аппарат не подтвердил обновление прошивки вовремя.'),
      findsOneWidget,
    );
    expect(find.text(error), findsNothing);
    await tester.tap(find.text('Скопировать ошибку'));
    await tester.pump();
    expect(copied, error);
  });

  testWidgets(
    'overview places telemetry first and the selected asset in its own card',
    (tester) async {
      await openOverview(tester);

      expect(find.text('IP 192.0.2.2'), findsOneWidget);
      expect(find.text('Used 16 KB (40%)'), findsOneWidget);
      expect(find.text('Device v1'), findsOneWidget);
      expect(find.text('Selected v2'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('wifi-relay-esp32s3.bin'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Unit status')).dy,
        lessThan(tester.getTopLeft(find.text('Release asset')).dy),
      );
      expect(find.text('Operating instructions'), findsNothing);
      expect(find.text('Diagram'), findsNothing);
    },
  );

  testWidgets(
    'overview puts operating instructions before the optional diagram',
    (tester) async {
      await openOverview(tester, documents: true);

      expect(find.text('Operating instructions'), findsOneWidget);
      expect(
        find.textContaining('switch the relay on', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(Image), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Release asset')).dy,
        lessThan(tester.getTopLeft(find.text('Operating instructions')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Operating instructions')).dy,
        lessThan(tester.getTopLeft(find.text('Diagram').first).dy),
      );
    },
  );
}
