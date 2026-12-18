import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_chart_transforms.dart';
import 'package:pepeunit_client/dashboards/dashboard_units.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';

final _time = DateTime.utc(2026);

DashboardSeries _series(
  String uuid,
  List<Object?> values, {
  String? type = 'float',
  String? unit,
  Map<String, String> fieldUnits = const {},
}) => DashboardSeries(
  unitIoUuid: uuid,
  name: uuid,
  dataType: type,
  unit: unit,
  fieldUnits: fieldUnits,
  points: [
    for (final (index, value) in values.indexed)
      DashboardPoint(
        time: _time.add(Duration(seconds: index)),
        value: value,
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a formula changes numeric samples and leaves gaps at undefined inputs',
    () {
      final source = _series('temperature', [-1, 0, 3, true]);
      final samples = DashboardChartTransforms(
        const DashboardValueTransform(formula: '(N - 1) / (N + 1)'),
        null,
      ).project([source], xy: false).series.single.points;
      expect(samples.map((point) => point.value), [null, -1, 0.5, null]);
      expect(
        samples.map((point) => point.time),
        source.points.map((point) => point.time),
      );
      expect(source.points.map((point) => point.value), [-1, 0, 3, true]);
    },
  );

  test(
    'a converter projects each registered unit and rejects mismatched units',
    () async {
      final units = await DashboardUnits.load();
      final pressure = _series('pressure', [101325], unit: 'Pa');
      final time = _series('time', [60], unit: 's');
      final result = DashboardChartTransforms(
        const DashboardValueTransform(unit: 'mm[Hg]'),
        null,
      ).project([pressure, time], xy: false, units: units);
      expect(result.series.first.points.single.value, closeTo(760, .02));
      expect(result.series.first.unit, 'mm[Hg]');
      expect(result.series.first.fixedUnit, isTrue);
      expect(result.series.last.points.single.value, isNull);
      expect(result.incompatibleUnits, isTrue);
      expect(pressure.points.single.value, 101325);
    },
  );

  test('an object formula produces a numeric series from complete rows', () {
    final source = _series('state', [
      {
        'memory': {'ram_free': 50, 'ram_size': 200},
      },
      '{"memory":{"ram_free":100,"ram_size":200}}',
      {
        'memory': {'ram_size': 400},
      },
      {
        'memory': {'ram_free': 100},
      },
    ], type: 'object');
    final result = DashboardChartTransforms(
      const DashboardValueTransform(
        formula: '100 * (memory.ram_size - memory.ram_free) / memory.ram_size',
      ),
      null,
    ).project([source], xy: false).series.single;
    expect(result.dataType, 'number');
    expect(result.points.map((point) => point.value), [75, 50, null, null]);
    expect(
      result.points.map((point) => point.time),
      source.points.map((point) => point.time),
    );
    expect(source.points.first.value, isA<Map>());
  });

  testWidgets('a stat formats device timestamps and uptime from the sample', (
    tester,
  ) async {
    const panel = DashboardPanel(
      uuid: 'tile',
      title: 'Device time',
      type: 'stat',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
      valueFormat: DashboardValueFormat.dateTimeMs,
    );
    expect(panel.toJson()['value_format'], 'datetime-ms');
    expect(
      DashboardPanel.fromJson(panel.toJson()).valueFormat,
      panel.valueFormat,
    );

    Widget show(DashboardValueFormat format, int value) => MaterialApp(
      home: PanelVisualization(
        type: 'stat',
        series: [
          _series('state', [value], type: 'int', unit: 'ms'),
        ],
        language: 'en',
        showTime: false,
        valueFormat: format,
      ),
    );
    await tester.pumpWidget(
      show(
        DashboardValueFormat.dateTimeMs,
        DateTime.utc(2026, 4, 5, 7, 8, 9).millisecondsSinceEpoch,
      ),
    );
    expect(find.text('2026-04-05 07:08:09 UTC'), findsOneWidget);
    await tester.pumpWidget(show(DashboardValueFormat.durationMs, 90061000));
    expect(find.text('1d 1h 1m 1s'), findsOneWidget);
  });

  test(
    'an XY chart transforms object fields and separate scalar sources by axis',
    () async {
      final units = await DashboardUnits.load();
      final transforms = DashboardChartTransforms(
        const DashboardValueTransform(formula: 'N ^ 2'),
        const DashboardValueTransform(unit: 'm'),
      );
      final object = _series(
        'position',
        [
          {'x': 2, 'y': 4000, 'label': 'probe'},
        ],
        type: 'object',
        fieldUnits: {'y': 'mm'},
      );
      final objectResult = transforms
          .project([object], xy: true, units: units)
          .series
          .single;
      expect(objectResult.points.single.value, {
        'x': 4,
        'y': 4,
        'label': 'probe',
      });
      expect(objectResult.fieldUnits, {'y': 'm'});

      final x = _series('distance', [3]);
      final y = _series('height', [2000], unit: 'mm');
      final paired = transforms.project([x, y], xy: true, units: units).series;
      expect(paired.first.points.single.value, 9);
      expect(paired.last.points.single.value, 2);
      expect(paired.last.unit, 'm');
    },
  );

  testWidgets(
    'a large value uses the target unit and reacts to a local formula',
    (tester) async {
      final series = [
        _series('temperature', [300], unit: 'K'),
      ];
      Widget show(DashboardValueTransform transform) => MaterialApp(
        home: PanelVisualization(
          type: 'stat',
          series: series,
          language: 'en',
          showTime: false,
          xTransform: transform,
        ),
      );
      await tester.pumpWidget(show(const DashboardValueTransform(unit: 'Cel')));
      await tester.runAsync(() => DashboardUnits.load());
      await tester.pumpAndSettle();
      expect(find.textContaining('°C'), findsOneWidget);

      await tester.pumpWidget(
        show(const DashboardValueTransform(formula: 'N / 2')),
      );
      await tester.pumpAndSettle();
      expect(find.text('150 K'), findsOneWidget);
      expect(find.textContaining('°C'), findsNothing);
    },
  );
}
