import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/billing/calibration.dart';
import 'package:pepeunit_client/billing/settings.dart';
import 'package:pepeunit_client/features/billing/controls.dart';
import 'package:pepeunit_client/features/billing/owner.dart';
import 'package:pepeunit_client/features/billing/owner_actions.dart';
import 'package:pepeunit_client/features/billing/tabs.dart';
import 'package:pepeunit_client/features/network/calibration_command.dart';
import 'package:pepeunit_client/features/network/instance_operations.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/instance_sections.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

const _url = 'https://owner.example/api/v1/instance';

class _Instance {
  bool running = false;
  bool failReport = false;
  int q = 1250;
  int previews = 0;
  List<Map<String, Object?>> samples = [];
  Completer<bool>? delayedPreview;
  int reports = 0;
  Completer<void>? delayedReport;
  final history = <String>[];
  int settingsReads = 0;
  List<Map<String, Object?>> runs = [];
  int starts = 0;
  final notices = <String>[];

  Map<String, Object?> get settings => {
    billingFlag: false,
    billingPrice: '1000000000',
    billingBonus: '0',
    billingAddress: null,
    billingRpc: <String>[],
    'pu_billing_calibrated_ops_per_second': q,
    calibratedAt: '2026-10-09T07:05:00Z',
    'pu_instance_pg_size_limit': 10000000,
    'pu_instance_cc_size_limit': 10000000,
    'pu_instance_network_speed_limit': 1000000,
    'pu_instance_network_monthly_traffic_limit': 1000000000,
    'pu_instance_network_traffic_reset_day': 1,
    'pu_instance_network_interfaces': '',
  };

  Future<http.Response> _handle(http.Request request) async {
    expect(request.url.host, 'owner.example');
    expect(request.headers['x-auth-token'], 'session');
    const database = {'used_bytes': 10, 'limit_bytes': 1000000};
    http.Response json(Object value) => http.Response(
      jsonEncode(value),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
    switch (request.url.path) {
      case '/api/v1/instance/settings':
        settingsReads++;
        return json(settings);
      case '/api/v1/billing/preview':
        previews++;
        final pending = delayedPreview;
        delayedPreview = null;
        return json({
          'is_calibrating': pending == null ? running : await pending.future,
          'samples': samples,
          'hours': [],
        });
      case '/api/v1/billing/history':
        expect(request.url.queryParameters['instance'], 'true');
        history.add(request.url.queryParameters['kind']!);
        return json({'total_count': 0, 'items': []});
      case '/api/v1/billing/calibration':
        if (request.method == 'GET') {
          reports++;
          final pending = delayedReport;
          delayedReport = null;
          if (pending != null) await pending.future;
          if (failReport) throw Exception('hidden-server-data');
          return json({
            'is_calibrating': running,
            'calibrated_ops_per_second': q,
            'calibrated_at': settings[calibratedAt],
            'runs': runs,
          });
        }
        expect(request.method, 'POST');
        starts++;
        running = true;
        return json({'ok': true});
      case '/api/v1/billing/broadcast':
        expect(request.method, 'POST');
        final data = jsonDecode(utf8.decode(request.bodyBytes)) as Map;
        expect(data.keys, ['message']);
        notices.add(data['message'] as String);
        return json({'ok': true});
      case '/api/v1/instance/storage':
        return json({'postgres': database, 'clickhouse': database});
      case '/api/v1/instance/resources/public':
        return json({
          'range_start': '2026-10-08T08:00:00Z',
          'range_end': '2026-10-09T08:00:00Z',
          'instance_load': [],
          'device_activity': [],
        });
      case '/api/v1/instance/traffic':
        return json({
          'period_start': '2026-10-01T00:00:00Z',
          'period_end': '2026-11-01T00:00:00Z',
          'elapsed_minutes': 10,
          'sampled_minutes': 10,
          'estimated_bytes': 0,
          'limit_bytes': 50000,
          'limit_percent': 0,
        });
      default:
        fail('Unexpected request ${request.url}');
    }
  }

  AppModel model({
    String role = 'Owner',
    bool supported = true,
    String language = 'en',
  }) {
    final model = AppModel(
      store: MemoryVaultStore(),
      client: MockClient(_handle),
    );
    addTearDown(model.dispose);
    model.vault.language = language;
    model.vault.instances.add(
      InstanceRecord(
        url: _url,
        active: true,
        token: 'session',
        userUuid: 'admin',
        role: role,
      ),
    );
    model.portraits[_url] = InstancePortrait(
      url: _url,
      version: '1.8.1',
      billing: supported ? false : null,
    );
    return model;
  }
}

Future<void> _open(
  WidgetTester tester,
  AppModel model,
  String section, {
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 920);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    AppScope(
      model: model,
      child: MaterialApp(
        home: Scaffold(
          body: InstancePage(url: _url, initialSection: section),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _toggleStages(WidgetTester tester) =>
    _tap(tester, find.byKey(const ValueKey('calibration-stages')));

Map<String, Object?> _run({bool failed = false}) => {
  'operation_uuid': failed ? 'failed' : 'first',
  'started_at': failed ? '2026-10-09T08:10:03Z' : '2026-10-09T07:04:02Z',
  'finished_at': failed ? '2026-10-09T08:10:04Z' : '2026-10-09T07:05:00Z',
  'status': failed ? 'Error' : 'Success',
  'ops_per_second': failed ? null : 5120,
  'stop_reason': failed ? 'measurement' : 'cpu',
  'resource_limit_percent': 70,
  'network_limit_bytes_per_second': 16777216,
  'step_seconds': 5,
  'steps': [
    if (!failed)
      for (final rate in [2560, 5120])
        {
          'messages_per_second': rate,
          'expected_messages': rate * 5,
          'processed_messages': rate * 5,
          'delivered_messages': rate * 5,
          'stored_messages': rate * 5,
          'duration_ms': 5003,
          'cpu_percent': rate == 2560 ? 53.2 : 74.5,
          'ram_percent': 29,
          'network_percent': 50,
          'network_bytes_per_second': 8388608,
          'stop_reason': rate == 2560 ? null : 'cpu',
        },
  ],
};

Map<String, Object?> _probe(
  int rate, {
  String? reason,
  num? brokerRate,
  int? window,
  int elapsed = 5000,
}) => {
  'messages_per_second': rate,
  for (final key in [
    'expected_messages',
    'processed_messages',
    'delivered_messages',
    'stored_messages',
    'mqtt_sent_messages',
    'mqtt_received_messages',
  ])
    key: 5 * rate,
  'duration_ms': elapsed + 100,
  'mqtt_window': window,
  'mqtt_elapsed_ms': elapsed,
  'mqtt_broker_sent_per_second': brokerRate,
  'stop_reason': reason,
};

void main() {
  test('server upper bounds retain microsecond precision in milliseconds', () {
    expect(calibrationP95(1, 'en'), 'p95 ≤ 0.001 ms');
    expect(calibrationP95(1000, 'ru'), 'p95 ≤ 1 мс');
    expect(calibrationP95(35109, 'en'), 'p95 ≤ 35.109 ms');
  });

  for (final (width, language) in [(350.0, 'ru'), (1280.0, 'en')]) {
    testWidgets(
      'adaptive search keeps the best rate and nearest failure in $language',
      (tester) async {
        final ru = language == 'ru';
        final run = _run()
          ..addAll({
            'route_count': 16,
            'mqtt_queue_limit': 1024,
            'mqtt_window': 256,
            'ops_per_second': 30000,
            'stop_reason': 'mqtt_delivery',
            'steps': [
              _probe(10000, reason: 'cpu'),
              _probe(20000, reason: 'mqtt_delivery', elapsed: 5704),
              _probe(
                15000,
                reason: 'mqtt_delivery',
                window: 256,
                elapsed: 5570,
              ),
              _probe(15000, brokerRate: 30024, window: 128),
              _probe(
                16000,
                reason: 'mqtt_delivery',
                window: 128,
                elapsed: 5354,
              ),
              _probe(
                16000,
                reason: 'mqtt_delivery',
                elapsed: 5051,
                window: 64,
                brokerRate: 31702.4,
              ),
              _probe(14000, brokerRate: 27995),
            ],
          });
        final instance = _Instance()
          ..q = 30000
          ..runs = [run];
        await _open(
          tester,
          instance.model(language: language),
          'calibration',
          width: width,
        );
        expect(find.text(ru ? 'Итог Q' : 'Final Q'), findsNothing);
        expect(
          find.byKey(const ValueKey('calibration-current-stat-throughput')),
          findsOneWidget,
        );
        final limit = find.textContaining(
          ru ? 'Ближайший непройденный этап' : 'Lowest failed rate above Q',
        );
        expect(limit, findsNothing);
        await _toggleStages(tester);
        expect(limit, findsOneWidget);
        expect(find.text(ru ? 'Итог Q' : 'Final Q'), findsOneWidget);
        expect(find.text(ru ? 'Предел' : 'Limit'), findsOneWidget);
        expect(
          find.textContaining(
            ru ? 'Подтверждённая нагрузка' : 'Confirmed throughput',
          ),
          findsOneWidget,
        );
        expect(
          find.text(ru ? 'Этапы калибровки' : 'Calibration stages'),
          findsOneWidget,
        );
        expect(
          find.text(ru ? 'Обработка сообщений' : 'Message processing'),
          findsOneWidget,
        );
        expect(find.text('MQTT'), findsOneWidget);
        expect(find.textContaining('EMQX · 30024 PUBLISH/'), findsOneWidget);
        expect(find.textContaining('EMQX · 31702.4 PUBLISH/'), findsOneWidget);
        expect(find.textContaining('27995 PUBLISH/'), findsNothing);
        expect(find.textContaining('5704'), findsNothing);
        expect(find.textContaining('5570'), findsNothing);
        expect(find.textContaining('5354'), findsNothing);
        expect(
          find.textContaining(
            ru ? 'очереди EMQX · 1024' : 'EMQX queue limit · 1024',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru ? 'Начальное окно · до 256' : 'Initial window · up to 256',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru ? 'Окно этапа · до 64' : 'Stage window · up to 64',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru ? '5051 мс при лимите 5050' : '5051 ms, exceeding the 5050',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(ru ? 'ответы MQTT · 5051' : 'replies · 5051'),
          findsOneWidget,
        );
        await _tap(tester, find.text(ru ? 'Итог Q' : 'Final Q'));
        expect(find.textContaining('EMQX · 30024 PUBLISH/'), findsNWidgets(2));
        expect(find.text('MQTT'), findsNWidgets(2));
        expect(
          find.textContaining(
            ru ? 'Окно этапа · до 128' : 'Stage window · up to 128',
          ),
          findsOneWidget,
        );
        await _toggleStages(tester);
        expect(find.text('MQTT'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'multiple routes expose the loop counts and server p95 in $language',
      (tester) async {
        final ru = language == 'ru';
        final run = _run()
          ..['route_count'] = 16
          ..['stop_reason'] = 'mqtt_delivery';
        ((run['steps'] as List).last as Map<String, Object?>).addAll({
          'cpu_percent': 43,
          'stop_reason': 'mqtt_delivery',
          'mqtt_sent_messages': 23217,
          'mqtt_received_messages': 21003,
          'mqtt_queue_full_drops': 14000,
          'mqtt_quota_drops': 71,
          'mqtt_max_lag_ms': 554,
          'routing_samples': 21341,
          'queue_p95_upper_micros': 250,
          'publish_p95_upper_micros': 1500,
        });
        final instance = _Instance()
          ..q = 5120
          ..runs = [run];
        await _open(
          tester,
          instance.model(language: language),
          'calibration',
          width: width,
        );
        await _toggleStages(tester);
        expect(
          find.textContaining(
            ru ? 'Маршрутов UnitIO · 16' : 'UnitIO routes · 16',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru ? 'Цикл обработки сообщений' : 'The message loop',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(ru ? '23217 из 25600' : '23217 of 25600'),
          findsOneWidget,
        );
        expect(
          find.textContaining(ru ? '21003 из 23217' : '21003 of 23217'),
          findsOneWidget,
        );
        final brokerDrops = ru
            ? 'Сбросы по всему брокеру EMQX за этап · переполнение очереди — 14000, превышение квоты — 71'
            : 'Broker-wide EMQX drops during the stage · queue full — 14000, quota exceeded — 71';
        expect(find.textContaining('$brokerDrops.'), findsOneWidget);
        expect(find.text(brokerDrops), findsOneWidget);
        expect(
          find.textContaining(ru ? 'допуске 500 мс' : '500 ms allowed'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru
                ? 'Подано в клиент MQTT · 23217'
                : 'Submitted to MQTT client · 23217',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru ? 'Замеров маршрутизации · 21341' : 'Routing samples · 21341',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru
                ? 'Очередь обработки · p95 ≤ 0.25 мс'
                : 'Processing queue · p95 ≤ 0.25 ms',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            ru
                ? 'Публикация до ACK · p95 ≤ 1.5 мс'
                : 'Publish to ACK · p95 ≤ 1.5 ms',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('max rate is the test ceiling, even after a failed attempt', (
    tester,
  ) async {
    final run = _run()
      ..['stop_reason'] = 'max_rate'
      ..['mqtt_rate_limit'] = 2560;
    final instance = _Instance()..runs = [run];
    await _open(tester, instance.model(), 'calibration');
    await _toggleStages(tester);
    expect(
      find.textContaining('test reached its maximum rate of 2560'),
      findsOneWidget,
    );
    expect(find.textContaining('Test ceiling 2560 msg/s'), findsOneWidget);
    expect(find.text('Final Q'), findsOneWidget);
    expect(find.text('Limit'), findsNothing);
    expect(find.textContaining('Lowest failed rate'), findsNothing);
  });

  testWidgets('failed calibration uses the last failure and retains Q', (
    tester,
  ) async {
    final run = _run(failed: true)
      ..['stop_reason'] = 'mqtt_delivery'
      ..['steps'] = [
        _probe(700, reason: 'mqtt_delivery', elapsed: 5263),
        _probe(1000, reason: 'mqtt_delivery', elapsed: 5132),
        _probe(500, reason: 'mqtt_delivery', elapsed: 5339),
        _probe(500),
      ];
    final instance = _Instance()..runs = [run];
    await _open(tester, instance.model(), 'calibration');
    expect(find.textContaining('Q was not changed'), findsOneWidget);
    expect(find.textContaining('Last failed stage'), findsNothing);
    await _toggleStages(tester);
    expect(find.textContaining('Last failed stage'), findsOneWidget);
    expect(find.textContaining('5132 ms, exceeding'), findsOneWidget);
    expect(find.textContaining('5263 ms'), findsNothing);
    expect(find.textContaining('5339 ms'), findsNothing);
    expect(find.text('Final Q'), findsNothing);
  });

  testWidgets('zero broker drops are shown only in the stage details', (
    tester,
  ) async {
    final run = _run()..['stop_reason'] = 'mqtt_delivery';
    ((run['steps'] as List).last as Map<String, Object?>).addAll({
      'stop_reason': 'mqtt_delivery',
      'mqtt_queue_full_drops': 0,
      'mqtt_quota_drops': null,
    });
    final instance = _Instance()..runs = [run];
    await _open(tester, instance.model(), 'calibration');
    await _toggleStages(tester);
    expect(find.textContaining('Broker-wide EMQX'), findsOneWidget);
    expect(
      find.text('Broker-wide EMQX drops during the stage · queue full — 0'),
      findsOneWidget,
    );
    expect(find.textContaining('quota exceeded'), findsNothing);
  });

  test('a threshold breach remains visible after rounding', () {
    expect(calibrationPercent(70), '70%');
    expect(calibrationPercent(70.0055, limit: 70), '70.01%');
    expect(calibrationPercent(70.00004, limit: 70), '>70%');
    expect(calibrationPercent(100, limit: 70), '100%');
    expect(calibrationPercent(null), '—');
  });
  testWidgets(
    'manual refresh retries a failed report request without leaking details',
    (tester) async {
      final instance = _Instance()..failReport = true;
      await _open(tester, instance.model(), 'calibration');
      expect(find.textContaining('hidden-server-data'), findsNothing);
      expect(
        find.textContaining('Could not retrieve the result'),
        findsOneWidget,
      );
      instance.failReport = false;
      await _tap(tester, find.text('Refresh data'));
      expect(
        find.textContaining('Could not retrieve the result'),
        findsNothing,
      );
      expect(find.text('1250'), findsOneWidget);
      expect(instance.reports, 2);
    },
  );

  for (final (reason, counter, threshold) in [
    (
      'mqtt_delivery',
      'Received 25000 replies. The stage target was 25600 messages.',
      '500 ms allowed',
    ),
    ('processing_timeout', 'UnitIO did not confirm', 'within 900 ms'),
    ('datapipe_timeout', 'confirmed 25599 of 25600 writes', '900 ms allowed'),
  ]) {
    testWidgets('$reason shows the measured delay and threshold', (
      tester,
    ) async {
      final run = _run()..['stop_reason'] = reason;
      ((run['steps'] as List).last as Map<String, Object?>).addAll({
        'cpu_percent': null,
        'stop_reason': reason,
        'mqtt_received_messages': 25000,
        'stored_messages': 25599,
        'mqtt_max_lag_ms': 508,
        'datapipe_wait_ms': 901,
      });
      final instance = _Instance()
        ..q = 5120
        ..runs = [run];
      await _open(tester, instance.model(), 'calibration', width: 350);
      await _toggleStages(tester);
      expect(find.textContaining('UnitIO routes · 1'), findsOneWidget);
      expect(find.textContaining('p95'), findsNothing);
      expect(find.textContaining('EMQX'), findsNothing);
      expect(find.textContaining('Stage window'), findsNothing);
      expect(find.textContaining('Submitted to MQTT client'), findsNothing);
      expect(find.textContaining(counter), findsOneWidget);
      expect(find.textContaining(threshold), findsOneWidget);
      expect(find.textContaining('Peak schedule lag · 508 ms'), findsOneWidget);
      expect(find.textContaining('DataPipe wait · 901 ms'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a live report updates by stage and stops polling when the tab closes',
    (tester) async {
      final run = _run()
        ..addAll({
          'status': 'Running',
          'ops_per_second': null,
          'stop_reason': null,
          'finished_at': null,
        });
      final instance = _Instance()
        ..running = true
        ..runs = [run];
      await _open(tester, instance.model(), 'calibration');
      expect(find.textContaining('Stages completed · 2'), findsOneWidget);
      expect(find.text('Calibration stages'), findsNothing);
      await _toggleStages(tester);
      expect(find.text('Calibration stages'), findsOneWidget);
      expect(find.text('Limit'), findsNothing);
      expect(find.text('Final Q'), findsNothing);
      expect(find.textContaining('Stored · 25600'), findsNothing);
      final result = _run();
      (result['steps'] as List).add(_probe(2560));
      instance.runs = [result];
      instance.running = false;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.textContaining('CPU · 74.5%'), findsOneWidget);
      expect(find.textContaining('Stored · 25600'), findsOneWidget);
      expect(find.text('Limit'), findsOneWidget);
      expect(find.text('Final Q'), findsOneWidget);
      instance.running = true;
      await _tap(tester, find.text('Refresh data'));
      await _tap(tester, find.byKey(const ValueKey('instance-section-ops')));
      final count = instance.reports;
      await tester.pump(const Duration(seconds: 10));
      expect(instance.reports, count);
    },
  );

  testWidgets('refresh during a calibration poll requests one fresh report', (
    tester,
  ) async {
    final instance = _Instance()..running = true;
    final model = instance.model();
    Future<void> show(int revision) async {
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(
            home: Scaffold(body: CalibrationCommand(refreshRevision: revision)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(0);
    expect(instance.reports, 1);
    expect(find.text('Refresh data'), findsNothing);
    final pending = instance.delayedReport = Completer<void>();
    await tester.pump(const Duration(seconds: 3));
    expect(instance.reports, 2);
    await show(1);
    await show(2);
    expect(instance.reports, 2);
    instance.running = false;
    instance.q = 3400;
    pending.complete();
    await tester.pumpAndSettle();
    expect(instance.reports, 3);
    expect(find.text('3400'), findsOneWidget);
    await show(2);
    await tester.pump(const Duration(seconds: 10));
    expect(instance.reports, 3);
  });

  testWidgets('calibration and resources share the monetization section', (
    tester,
  ) async {
    final instance = _Instance();
    await _open(tester, instance.model(), 'resource-limits');
    final settings = find.byKey(const ValueKey('instance-section-settings'));
    final billing = find.byKey(const ValueKey('instance-section-billing'));
    final calibration = find.byKey(const ValueKey(MonetizationTab.calibration));
    expect(
      tester.getTopLeft(billing).dy,
      greaterThan(tester.getTopLeft(settings).dy),
    );
    expect(
      find.byKey(const ValueKey('instance-section-calibration')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey(MonetizationTab.history)), findsOneWidget);
    await _tap(tester, calibration);
    expect(find.byType(CalibrationCommand), findsOneWidget);
    expect(find.byType(OwnerBilling), findsNothing);
    expect(instance.reports, 1);
    await _tap(tester, find.byKey(const ValueKey('instance-section-ops')));
    expect(find.byType(InstanceOperations), findsOneWidget);
    expect(find.byType(CalibrationCommand), findsNothing);
    await _tap(tester, billing);
    await _tap(tester, calibration);
    expect(instance.reports, 2);
  });

  testWidgets(
    'resource statistics respond to drafts and preserve unrelated values',
    (tester) async {
      final instance = _Instance()
        ..samples = [
          {
            'cpu_percent': 10,
            'ram_percent': 30,
            'network_rx_bytes_per_second': 400000,
            'network_tx_bytes_per_second': 100000,
            'forecast_bytes': 700000000,
            'pg_used_bytes': 3000000,
            'cc_used_bytes': 2000000,
          },
        ];
      await _open(tester, instance.model(), 'resource-limits');
      Finder value(String metric, String text) => find.descendant(
        of: find.byKey(ValueKey('billing-resources-stat-$metric')),
        matching: find.text(text),
      );
      final speed = find.descendant(
        of: find.byKey(
          const ValueKey('setting-pu_instance_network_speed_limit'),
        ),
        matching: find.byType(TextField),
      );
      expect(value('disk', '25 %'), findsOneWidget);
      expect(value('channel', '50 %'), findsOneWidget);
      expect(value('traffic', '70 %'), findsOneWidget);
      await tester.enterText(speed, '');
      await tester.pumpAndSettle();
      expect(value('channel', '—'), findsOneWidget);
      expect(value('disk', '25 %'), findsOneWidget);
      expect(value('traffic', '70 %'), findsOneWidget);
      await tester.enterText(speed, '1');
      await tester.pumpAndSettle();
      expect(value('channel', '47.6 %'), findsOneWidget);
      expect(instance.previews, 1);
      expect(instance.settingsReads, 1);
    },
  );

  testWidgets(
    'returning to billing ignores the previous tab visit’s late preview',
    (tester) async {
      final instance = _Instance();
      final model = instance.model()..targetSettings = instance.settings;
      await _open(tester, model, 'calibration');
      final pending = instance.delayedPreview = Completer<bool>();
      await tester.tap(find.text('Billing'));
      await tester.pump();
      await tester.pump();
      expect(instance.previews, 1);
      await tester.tap(find.text('Calibration'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Billing'));
      expect(instance.previews, 2);
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(find.textContaining('Calibration in progress'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the rate, resource and calculator drafts survive tab and width changes',
    (tester) async {
      final instance = _Instance();
      await _open(tester, instance.model(), 'billing');
      final price = find.descendant(
        of: find.byType(AmountField).first,
        matching: find.byType(TextField),
      );
      Finder field(String key) => find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(TextField),
      );
      final messages = field('scenario-local');
      final capacity = field('setting-pu_instance_pg_size_limit');
      await tester.enterText(price, '2.25');
      await tester.pumpAndSettle();
      await tester.enterText(messages, '1700');
      await tester.pumpAndSettle();
      await tester.enterText(price, '');
      await tester.pumpAndSettle();
      expect(messages, findsNothing);
      await tester.enterText(price, '2.25');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(messages).controller!.text, '1700');
      await _tap(tester, find.text('Instance resources'));
      expect(find.byType(AmountField), findsNothing);
      await tester.enterText(capacity, '2048');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Billing · Instance resources'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Calibration'));
      expect(instance.previews, 1);
      tester.view.physicalSize = const Size(350, 760);
      await tester.pumpAndSettle();
      Future<void> select(String label) async {
        await _tap(tester, find.byType(BillingTabs<MonetizationTab>));
        await _tap(tester, find.widgetWithText(MenuItemButton, label));
      }

      await select('Billing');
      expect(tester.widget<TextField>(price).controller!.text, '2.25');
      expect(tester.widget<TextField>(messages).controller!.text, '1700');
      expect(find.text('After change'), findsWidgets);
      await select('Instance resources');
      expect(tester.widget<TextField>(capacity).controller!.text, '2048');
      expect(instance.settingsReads, 1);
      expect(instance.previews, 2);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (role, width) in [('Owner', 350.0), ('Admin', 1280.0)]) {
    testWidgets('$role opens history without loading private settings', (
      tester,
    ) async {
      final instance = _Instance();
      await _open(
        tester,
        instance.model(role: role),
        'billing-history',
        width: width,
      );
      expect(find.text('No transactions'), findsOneWidget);
      await _tap(tester, find.text('Deposits'));
      await _tap(tester, find.text('Bonuses'));
      expect(instance.history, ['hours', 'deposits', 'bonuses']);
      expect(instance.settingsReads, 0);
      expect(instance.previews, 0);
      expect(instance.reports, 0);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [350.0, 1280.0]) {
    for (final language in ['ru', 'en']) {
      testWidgets(
        'Admin sees saved Q, limiting stage and history in $language at $width',
        (tester) async {
          final ru = language == 'ru';
          final instance = _Instance()
            ..q = 5120
            ..runs = [_run(failed: true), _run()];
          final model = instance.model(role: 'Admin', language: language);
          await _open(tester, model, 'calibration', width: width);
          expect(instance.settingsReads, 0);
          expect(instance.previews, 0);
          expect(instance.reports, 1);
          expect(() => model.startCalibration(), throwsStateError);
          expect(
            find.text(ru ? 'Запустить калибровку' : 'Start calibration'),
            findsNothing,
          );
          expect(find.text('5120'), findsOneWidget);
          expect(
            find.textContaining(
              ru ? 'Значение Q не изменено' : 'Q was not changed',
            ),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              ru
                  ? 'Проверьте сетевые интерфейсы'
                  : 'Check the network interfaces',
            ),
            findsOneWidget,
          );
          await _tap(tester, find.byKey(const ValueKey('calibration-history')));
          await _tap(tester, find.textContaining('07:04:02 UTC'));
          await _toggleStages(tester);
          expect(find.textContaining('CPU · 74.5%'), findsOneWidget);
          expect(find.textContaining('10240'), findsWidgets);
          expect(
            find.textContaining(ru ? 'Сохранено · 25600' : 'Stored · 25600'),
            findsOneWidget,
          );
          expect(
            find.textContaining(ru ? '8.00 МиБ/с' : '8.00 MiB/s'),
            findsOneWidget,
          );
          expect(
            find.textContaining(ru ? 'Устойчиво · 2560' : 'Stable · 2560'),
            findsOneWidget,
          );
          expect(instance.starts, 0);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  test(
    'announcements are owner-only and distinct from notification settings',
    () {
      InstanceSectionSelection open(
        String id, {
        bool supported = true,
        bool owner = true,
      }) => selectInstanceSection(
        id,
        signedIn: true,
        owner: owner,
        staff: true,
        canModeratePeer: false,
        billingSupported: supported,
      );
      expect(open('notifications').active, InstanceSection.settings);
      expect(open('announcements').active, InstanceSection.announcements);
      for (final selection in [
        open('announcements', owner: false),
        open('announcements', supported: false),
      ]) {
        expect(selection.active, InstanceSection.overview);
        expect(selection.menu, isNot(contains(InstanceSection.announcements)));
      }
    },
  );

  for (final (width, language) in [(380.0, 'en'), (1320.0, 'ru')]) {
    testWidgets('dashboard limits open a separate billing section at $width', (
      tester,
    ) async {
      final instance = _Instance();
      await _open(
        tester,
        instance.model(language: language),
        'resources',
        width: width,
      );
      await _tap(
        tester,
        find.text(language == 'ru' ? 'Настроить лимиты' : 'Edit limits'),
      );
      final sections = find.byKey(const ValueKey('instance-sections'));
      final label = language == 'ru' ? 'Монетизация' : 'Monetization';
      final billing = find.byKey(const ValueKey('instance-section-billing'));
      final mqtt = find.byKey(const ValueKey('instance-setting-mqtt'));
      expect(mqtt, findsNothing);
      expect(find.byType(OwnerBilling), findsOneWidget);
      expect(find.byType(OwnerAnnouncements), findsNothing);
      expect(find.byType(CalibrationCommand), findsNothing);
      for (final metric in ['capacity', 'disk', 'channel', 'traffic']) {
        final tile = find.byKey(ValueKey('billing-resources-stat-$metric'));
        expect(tile, findsOneWidget);
        if (metric != 'capacity') {
          expect(
            find.descendant(of: tile, matching: find.text('—')),
            findsOneWidget,
          );
        }
      }
      expect(
        find.byKey(const ValueKey('setting-pu_instance_pg_size_limit')),
        findsOneWidget,
      );
      expect(
        find.text(
          language == 'ru' ? 'Калькулятор расходов' : 'Cost calculator',
        ),
        findsNothing,
      );
      if (width < 500) {
        expect(
          find.descendant(of: sections, matching: find.text(label)),
          findsOneWidget,
        );
        await _tap(tester, sections);
        await _tap(tester, find.widgetWithText(MenuItemButton, 'Settings'));
      } else {
        expect(
          find.descendant(of: billing, matching: find.text(label)),
          findsOneWidget,
        );
        await _tap(
          tester,
          find.byKey(const ValueKey('instance-section-settings')),
        );
      }
      expect(find.byType(OwnerBilling), findsNothing);
      expect(
        find.byKey(const ValueKey('instance-setting-resource-limits')),
        findsNothing,
      );
      await _tap(tester, mqtt);
      if (width < 500) {
        await _tap(tester, sections);
        await _tap(tester, find.widgetWithText(MenuItemButton, label));
      } else {
        await _tap(tester, billing);
      }
      expect(find.byType(OwnerBilling), findsOneWidget);
      expect(
        find.text(
          language == 'ru' ? 'Калькулятор расходов' : 'Cost calculator',
        ),
        findsOneWidget,
      );
      expect(mqtt, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('overview keeps exact prices behind compact rates at $width', (
      tester,
    ) async {
      final model = _Instance().model(role: 'User', language: language);
      final ru = language == 'ru';
      model.portraits[_url] = portraitFromJson({
        'version': '1.8.1',
        'feature_flags': {billingFlag: true},
        'settings': {
          'billing_message_price_wei': '12345678900',
          'billing_storage_price_wei': '3.5',
          'billing_daily_bonus_wei': '100000000000',
        },
      }, url: _url);
      await _open(tester, model, 'overview', width: width);
      for (final (key, label, value) in [
        (
          'messages',
          ru ? '3 600 сообщений' : '3,600 messages',
          '≈ 12.346 Gwei',
        ),
        (
          'storage',
          ru ? '1 ГБ за час' : '1 GB for 1 hour',
          '0.0000000035 Gwei',
        ),
        ('bonus', ru ? 'Бонус в день' : 'Daily bonus', '100 Gwei'),
      ]) {
        final tile = find.byKey(ValueKey('instance-prices-stat-$key'));
        expect(
          find.descendant(of: tile, matching: find.text(label)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: tile, matching: find.text(value)),
          findsOneWidget,
        );
      }
      expect(find.byTooltip('0.0000001 ETH'), findsOneWidget);
      expect(find.byTooltip('0.0000000123456789 ETH'), findsOneWidget);
      expect(find.byTooltip('0.0000000000000000035 ETH'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'the owner sends exactly the message shown in the updated preview',
    (tester) async {
      final instance = _Instance();
      await _open(tester, instance.model(language: 'ru'), 'ops');
      await _tap(
        tester,
        find.byKey(const ValueKey('instance-section-announcements')),
      );
      expect(find.byType(OwnerAnnouncements), findsOneWidget);
      final field = find.descendant(
        of: find.byType(OwnerAnnouncements),
        matching: find.byType(TextField),
      );
      expect(field, findsOneWidget);
      expect(find.text('Заголовок'), findsNothing);
      expect(find.text('Предпросмотр'), findsOneWidget);
      await tester.enterText(field, '  Начало в 12:00 UTC  ');
      await tester.pumpAndSettle();
      expect(find.text('Начало в 12:00 UTC'), findsOneWidget);
      await _tap(tester, find.text('Отправить всем'));
      expect(instance.notices, isEmpty);
      const message = 'Начало в 13:00 UTC\nПродолжительность 10 минут.';
      await tester.enterText(field, '  $message  ');
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.text('Подтвердить'), findsNothing);
      await _tap(tester, find.text('Отправить всем'));
      await _tap(tester, find.text('Подтвердить'));
      expect(instance.notices, [message]);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(find.text('Введите сообщение.'), findsOneWidget);
      expect(find.text('Оповещение отправлено'), findsOneWidget);
    },
  );

  testWidgets(
    'the full 4096 character allowance is available for the message',
    (tester) async {
      final instance = _Instance();
      await _open(tester, instance.model(), 'announcements', width: 340);
      final field = find.byType(TextField);
      final send = find.widgetWithText(CatalogButton, 'Send to everyone');
      bool enabled() => tester.widget<CatalogButton>(send).onPressed != null;
      await tester.enterText(field, '   ');
      await tester.pumpAndSettle();
      expect(enabled(), isFalse);
      expect(find.text('Enter a message.'), findsOneWidget);
      await tester.enterText(field, '📣${'x' * 4096}');
      await tester.pumpAndSettle();
      expect(enabled(), isFalse);
      expect(find.text('4097 / 4096'), findsOneWidget);
      await tester.enterText(field, '📣${'x' * 4095}');
      await tester.pumpAndSettle();
      expect(find.text('4096 / 4096'), findsOneWidget);
      expect(enabled(), isTrue);
      expect(instance.notices, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'calibration waits for confirmation and polls only while active',
    (tester) async {
      final instance = _Instance();
      await _open(tester, instance.model(), 'calibration', width: 360);
      expect(find.byType(InstanceOperations), findsNothing);
      expect(find.textContaining('No stages were recorded'), findsOneWidget);
      expect(find.text('1250'), findsOneWidget);
      expect(find.text('2026-10-09 07:05 UTC'), findsOneWidget);
      await _tap(tester, find.text('Start calibration'));
      expect(find.textContaining('All user units will pause'), findsOneWidget);
      expect(instance.starts, 0);
      await _tap(tester, find.text('Confirm'));
      expect(instance.starts, 1);
      expect(find.textContaining('Calibration in progress'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(instance.reports, 3);
      expect(instance.previews, 0);
      instance.running = false;
      instance.q = 3300;
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(find.text('3300'), findsOneWidget);
      expect(find.textContaining('Calibration in progress'), findsNothing);
      await tester.pump(const Duration(seconds: 11));
      expect(instance.reports, 4);
    },
  );

  testWidgets('DataPipe off hides calibration and skips its preview', (
    tester,
  ) async {
    final instance = _Instance();
    final model = instance.model();
    model.portraits[_url] = model.portraits[_url]!.copyWith(
      datapipe: false,
      federation: false,
    );
    await _open(tester, model, 'ops');
    expect(find.byType(CalibrationCommand), findsNothing);
    expect(
      find.byKey(const ValueKey('instance-section-billing')),
      findsOneWidget,
    );
    expect(find.text('Poll neighbors'), findsNothing);
    expect(
      find.byKey(const ValueKey('instance-section-calibration')),
      findsNothing,
    );
    expect(instance.reports, 0);
    expect(instance.previews, 0);
    final types = model.availableNoticeTypes('Owner');
    for (final type in [
      'DataPipeAlert',
      'Calibration',
      'ScanAllPeers',
      'ScanPeer',
      'FederationPending',
    ]) {
      expect(types, isNot(contains(type)));
    }
    expect(types, contains('OwnerAnnouncement'));
  });

  for (final (role, supported) in [
    ('User', true),
    ('Admin', true),
    ('Owner', false),
  ]) {
    testWidgets(
      'commands omit calibration and announcements for $role with support=$supported',
      (tester) async {
        final instance = _Instance();
        await _open(
          tester,
          instance.model(role: role, supported: supported),
          'ops',
        );
        expect(find.byType(CalibrationCommand), findsNothing);
        expect(
          find.byKey(const ValueKey('instance-section-announcements')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('instance-section-billing')),
          role == 'Admin' ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(const ValueKey('instance-section-calibration')),
          findsNothing,
        );
        expect(instance.reports, 0);
        expect(instance.previews, 0);
        expect(instance.starts, 0);
      },
    );
  }
}
