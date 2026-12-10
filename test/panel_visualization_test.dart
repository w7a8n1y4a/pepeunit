import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_values.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';

void main() {
  test('decimal prefixes keep three significant digits at boundaries', () {
    String bytes(double value) =>
        dashboardNumberLabel(value, unit: 'By', language: 'ru');

    expect(bytes(92000000), '92 МБ');
    expect(bytes(999999999), '999 МБ');
    expect(bytes(1000000000), '1 ГБ');
    expect(bytes(1234567890), '1,23 ГБ');
    expect(bytes(9999000000), '9,99 ГБ');
    expect(dashboardNumberLabel(1900, unit: 'ms', language: 'en'), '1.9 s');
    expect(dashboardNumberLabel(.0001234, language: 'en'), '0.000123');
    expect(dashboardUnitLabel('Mbit/s', language: 'ru'), 'Мбит/с');
    expect(dashboardUnitLabel('Cel', language: 'ru'), '°C');
  });

  test('numeric array inherits the unit and range of its items', () {
    final schema = DashboardSourceSchema.fromDefinition({
      'type': 'object',
      'fields': {
        'readings': {
          'type': 'array',
          'items': {'type': 'float', 'unit': 'Cel', 'min': -100, 'max': 100},
        },
      },
    });
    final array = schema.field('readings')!;
    expect(array.isNumericArray, isTrue);
    expect(array.unit, 'Cel');
    expect(array.min, -100);
    expect(array.max, 100);
  });

  testWidgets('latest text formats a byte field even if DataPipe sent text', (
    tester,
  ) async {
    await _show(
      tester,
      'text',
      DashboardSeries(
        unitIoUuid: 'ram',
        name: 'memory.ram_free',
        dataType: 'int',
        unit: 'By',
        points: [DashboardPoint(time: _start, value: '37812345678')],
      ),
    );

    expect(find.text('37,8 ГБ'), findsOneWidget);
  });

  testWidgets('unitless values and sample counts keep their exact integers', (
    tester,
  ) async {
    final source = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'output_counter',
      dataType: 'int',
      sampleCount: 1234567,
      points: [DashboardPoint(time: _start, value: '1234')],
    );

    await _show(tester, 'stat', source, width: 128);
    expect(find.text('1234'), findsOneWidget);
    await _show(tester, 'stat', source, statistic: 'count', width: 128);
    expect(find.text('1234567'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('numeric arrays appear as dated series and as a distribution', (
    tester,
  ) async {
    final source = DashboardSeries(
      unitIoUuid: 'readings',
      name: 'readings',
      unit: 'Cel',
      dataType: 'array',
      points: [
        DashboardPoint(time: _start, value: [22.5, 23]),
        DashboardPoint(
          time: _start.add(const Duration(seconds: 10)),
          value: [23, 24],
        ),
      ],
    );
    await _show(tester, 'timeseries', source);
    expect(find.text(_zone(_start)), findsOneWidget);
    expect(find.text('readings [0]'), findsOneWidget);
    expect(find.text('readings [1]'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('readings [0]')).style!.fontSize,
      greaterThanOrEqualTo(16),
    );

    await _show(tester, 'histogram', source);
    expect(find.text('Число отсчётов'), findsOneWidget);
    final chart = tester.getRect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == 'readings',
      ),
    );
    await tester.tapAt(Offset(chart.left + chart.width * .46, chart.center.dy));
    await tester.pump();
    expect(find.textContaining(RegExp(r'^readings\n.+ · 2$')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'automatic value axes follow samples and preserve manual bounds',
    (tester) async {
      final counters = DashboardSeries(
        unitIoUuid: 'counter',
        name: 'output_counter',
        dataType: 'array',
        min: -9223372036854775808.0,
        max: 9223372036854775807.0,
        points: [
          DashboardPoint(time: _start, value: [20, 40]),
        ],
      );
      await _show(tester, 'timeseries', counters);
      var plot = _paintedPlot(tester);
      expect(_dotDistance(plot).abs(), greaterThan(plot.size.height * .6));

      await _show(tester, 'timeseries', counters, minimum: 0, maximum: 200);
      plot = _paintedPlot(tester);
      expect(_dotDistance(plot).abs(), lessThan(plot.size.height * .2));
    },
  );

  testWidgets('a last sample outside the period shows its actual local time', (
    tester,
  ) async {
    final instant = _start.add(const Duration(milliseconds: 125));
    await _show(
      tester,
      'timeseries',
      DashboardSeries(
        unitIoUuid: 'counter',
        name: 'output_counter',
        dataType: 'int',
        points: [DashboardPoint(time: instant, value: 42)],
      ),
      start: _start.add(const Duration(hours: 1)),
      end: _start.add(const Duration(hours: 2)),
      width: 220,
      scaler: const TextScaler.linear(1.75),
    );
    final plot = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics && widget.properties.label == 'output_counter',
    );
    await tester.tapAt(tester.getCenter(plot));
    await tester.pump();
    final time = instant.toLocal();
    String pad(int number) => number.toString().padLeft(2, '0');
    expect(
      find.textContaining(
        '${pad(time.hour)}:${pad(time.minute)}:00.125 ${_zone(instant)} · 42',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('logs open at the newest entry and put it below older entries', (
    tester,
  ) async {
    await _show(
      tester,
      'logs',
      DashboardSeries(
        unitIoUuid: 'log',
        name: 'device.log',
        points: [
          DashboardPoint(
            time: _start,
            value: [
              {
                'level': 'Info',
                'text': 'last message',
                'create_datetime': '2026-01-10T00:00:40Z',
              },
              {
                'level': 'Debug',
                'text': 'first message',
                'create_datetime': '2026-01-10T00:00:15Z',
              },
            ],
          ),
        ],
      ),
    );
    final first = find.text('first message');
    final last = find.text('last message');
    expect(
      tester.getTopLeft(last).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
    expect(tester.getBottomLeft(last).dy, greaterThan(230));
  });
}

final _start = DateTime.utc(2026, 1, 10);

String _zone(DateTime instant) {
  final offset = instant.toLocal().timeZoneOffset.inMinutes;
  if (offset == 0) return 'UTC';
  final minutes = offset.abs();
  String pad(int number) => number.toString().padLeft(2, '0');
  return 'UTC${offset > 0 ? '+' : '−'}${pad(minutes ~/ 60)}:${pad(minutes % 60)}';
}

({CustomPainter painter, Size size}) _paintedPlot(WidgetTester tester) {
  final chart = find.byWidgetPredicate(
    (widget) => widget is CustomPaint && widget.painter != null,
  );
  return (
    painter: tester.widget<CustomPaint>(chart).painter!,
    size: tester.getSize(chart),
  );
}

double _dotDistance(({CustomPainter painter, Size size}) plot) {
  final centers = <Offset>[];
  expect(
    (Canvas canvas) => plot.painter.paint(canvas, plot.size),
    paints..everything((method, arguments) {
      if (method == #drawCircle) centers.add(arguments[0] as Offset);
      return true;
    }),
  );
  expect(centers, hasLength(2));
  return centers[1].dy - centers[0].dy;
}

Future<void> _show(
  WidgetTester tester,
  String type,
  DashboardSeries source, {
  String statistic = 'last',
  double width = 440,
  double? minimum,
  double? maximum,
  DateTime? start,
  DateTime? end,
  TextScaler scaler = TextScaler.noScaling,
}) => tester.pumpWidget(
  MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: child!,
    ),
    home: Scaffold(
      body: SizedBox(
        width: width,
        height: 245,
        child: PanelVisualization(
          type: type,
          series: [source],
          language: 'ru',
          statistic: statistic,
          minimum: minimum,
          maximum: maximum,
          start: start,
          end: end,
        ),
      ),
    ),
  ),
);
