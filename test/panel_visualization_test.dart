import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_values.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';
import 'package:pepeunit_client/features/units/unit_panels.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';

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
    expect(schema.hasNumericDescendants(null), isTrue);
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
    expect(find.text('output_counter'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsNothing);
    expect(tester.getRect(find.text('1234')).width, greaterThan(100));
    await _show(tester, 'stat', source, statistic: 'count', width: 128);
    expect(find.text('1234567'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stat and progress colors use the numeric value and range', (
    tester,
  ) async {
    final source = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'Counter',
      sampleCount: 25,
      points: [DashboardPoint(time: _start, value: 75)],
    );
    await _show(
      tester,
      'stat',
      source,
      colors: const DashboardColors(start: '#12AB34'),
    );
    expect(
      tester.widget<Text>(find.text('75')).style!.color,
      const Color(0xFF12AB34),
    );

    await _show(
      tester,
      'stat',
      source,
      statistic: 'count',
      colors: _gradient,
      minimum: 0,
      maximum: 100,
    );
    expect(
      tester.widget<Text>(find.text('25')).style!.color,
      Color.lerp(_lowColor, _highColor, .25),
    );

    await _show(
      tester,
      'bargauge',
      source,
      colors: _gradient,
      minimum: 0,
      maximum: 100,
    );
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, .75);
    expect(progress.color, Color.lerp(_lowColor, _highColor, .75));
  });

  testWidgets('a gradient colors continuous lines and isolated values by Y', (
    tester,
  ) async {
    await _show(
      tester,
      'timeseries',
      DashboardSeries(
        unitIoUuid: 'readings',
        name: 'Readings',
        points: [
          for (final (index, value) in [0, null, 25, 75, null, 100].indexed)
            DashboardPoint(
              time: _start.add(Duration(minutes: index)),
              value: value,
            ),
        ],
      ),
      colors: _gradient,
      minimum: 0,
      maximum: 100,
    );
    final plot = _paintedPlot(tester);
    final colors = <Color>[];
    var gradientPath = false;
    expect(
      (Canvas canvas) => plot.painter.paint(canvas, plot.size),
      paints..everything((method, arguments) {
        if (method == #drawCircle) colors.add((arguments[2] as Paint).color);
        if (method == #drawPath) {
          gradientPath |= (arguments[1] as Paint).shader != null;
        }
        return true;
      }),
    );
    expect(gradientPath, isTrue);
    expect(colors, [_lowColor, _highColor]);
  });

  testWidgets('bar colors follow displayed means', (tester) async {
    final source = DashboardSeries(
      unitIoUuid: 'readings',
      name: 'Readings',
      points: [
        DashboardPoint(time: _start, value: 0),
        DashboardPoint(
          time: _start.add(const Duration(seconds: 1)),
          value: 100,
        ),
        DashboardPoint(
          time: _start.add(const Duration(minutes: 45)),
          value: 100,
        ),
      ],
    );
    await _show(
      tester,
      'barchart',
      source,
      colors: _gradient,
      minimum: 0,
      maximum: 100,
      start: _start,
      end: _start.add(const Duration(hours: 1)),
    );
    final plot = _paintedPlot(tester);
    final colors = <Color>[];
    expect(
      (Canvas canvas) => plot.painter.paint(canvas, plot.size),
      paints..everything((method, arguments) {
        if (method == #drawRect) colors.add((arguments[1] as Paint).color);
        return true;
      }),
    );
    expect(colors, [Color.lerp(_lowColor, _highColor, .5), _highColor]);
  });

  testWidgets('pie charts use the latest array items and numeric object keys', (
    tester,
  ) async {
    await _show(
      tester,
      'piechart',
      DashboardSeries(
        unitIoUuid: 'temperatures',
        name: 'Temperature',
        unit: 'Cel',
        dataType: 'array',
        points: [
          DashboardPoint(time: _start, value: [40, 60]),
          DashboardPoint(
            time: _start.add(const Duration(minutes: 1)),
            value: [5, 15],
          ),
        ],
      ),
    );
    expect(find.text('[0] · 5 °C (25%)'), findsOneWidget);
    expect(find.text('[1] · 15 °C (75%)'), findsOneWidget);

    final schema = DashboardSourceSchema.fromDefinition({
      'type': 'object',
      'fields': {
        'memory': {
          'type': 'object',
          'fields': {
            'ram_free': {'type': 'int', 'unit': 'By'},
            'flash_free': {'type': 'int', 'unit': 'By'},
            'description': {'type': 'string'},
          },
        },
      },
    });
    await _show(
      tester,
      'piechart',
      DashboardSeries(
        unitIoUuid: 'state',
        name: 'State · memory',
        points: [
          DashboardPoint(
            time: _start,
            value: '{"ram_free":2000,"flash_free":6000,"description":"OK"}',
          ),
        ],
      ).withSchema(schema, fieldPath: 'memory'),
    );
    expect(schema.hasNumericDescendants('memory'), isTrue);
    expect(find.text('ram_free · 2 кБ (25%)'), findsOneWidget);
    expect(find.text('flash_free · 6 кБ (75%)'), findsOneWidget);
    expect(find.textContaining('description'), findsNothing);

    await _show(
      tester,
      'piechart',
      DashboardSeries(
        unitIoUuid: 'state',
        name: 'State',
        dataType: 'string',
        points: [DashboardPoint(time: _start, value: '{"used":1,"free":3}')],
      ),
    );
    expect(find.text('used · 1 (25%)'), findsOneWidget);
    expect(find.text('free · 3 (75%)'), findsOneWidget);
  });

  testWidgets('table column choices apply in wide and compact tiles', (
    tester,
  ) async {
    final source = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'Output counter',
      points: [DashboardPoint(time: _start, value: 54)],
    );
    await _show(tester, 'table', source, showTime: false);
    expect(find.text('Время'), findsNothing);
    expect(find.text('Источник'), findsOneWidget);
    expect(find.text('Output counter'), findsOneWidget);

    await _show(tester, 'table', source, showSource: false, width: 200);
    expect(find.textContaining('Output counter'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsOneWidget);

    await _show(
      tester,
      'table',
      source,
      showTime: false,
      showSource: false,
      width: 200,
    );
    expect(find.textContaining('Output counter'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsNothing);
    expect(find.text('54'), findsOneWidget);
  });

  testWidgets('text and multi-source stats can show only the values', (
    tester,
  ) async {
    final source = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'Output counter',
      points: [DashboardPoint(time: _start, value: 54)],
    );
    await _show(tester, 'text', source, showTime: false);
    expect(find.text('Output counter'), findsOneWidget);
    expect(find.textContaining(_zone(_start)), findsNothing);

    await _show(tester, 'text', source, showSource: false);
    expect(find.text('Output counter'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsOneWidget);
    expect(find.text('54'), findsOneWidget);

    await _show(
      tester,
      'stat',
      source,
      additionalSources: [
        DashboardSeries(
          unitIoUuid: 'other',
          name: 'Other counter',
          points: [DashboardPoint(time: _start, value: 87)],
        ),
      ],
      showTime: false,
      showSource: false,
    );
    expect(find.textContaining('counter'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsNothing);
    expect(find.text('54'), findsOneWidget);
    expect(find.text('87'), findsOneWidget);
  });

  testWidgets('gauges and pie charts can omit source names', (tester) async {
    final source = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'Output counter',
      points: [DashboardPoint(time: _start, value: 54)],
    );
    for (final type in ['gauge', 'bargauge', 'piechart']) {
      await _show(tester, type, source);
      expect(find.textContaining('Output counter'), findsOneWidget);
      await _show(tester, type, source, showSource: false);
      expect(find.textContaining('Output counter'), findsNothing);
      expect(
        find.text(type == 'piechart' ? '54 (100%)' : '54'),
        findsOneWidget,
      );
    }

    await _show(
      tester,
      'piechart',
      source,
      additionalSources: [
        DashboardSeries(
          unitIoUuid: 'memory',
          name: 'Memory',
          points: [
            DashboardPoint(time: _start, value: {'free': 18}),
          ],
        ),
      ],
      showSource: false,
    );
    expect(find.textContaining('Memory'), findsNothing);
    expect(find.text('free · 18 (25%)'), findsOneWidget);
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
    final source = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'output_counter',
      dataType: 'int',
      points: [DashboardPoint(time: instant, value: 42)],
    );
    await _show(
      tester,
      'timeseries',
      source,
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

    await _show(
      tester,
      'timeseries',
      source,
      showTime: false,
      showSource: false,
    );
    final painted = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter != null,
    );
    await tester.tapAt(tester.getCenter(painted));
    await tester.pump();
    expect(find.text('42'), findsOneWidget);
    expect(find.text(_zone(instant)), findsOneWidget);
    expect(find.textContaining('output_counter'), findsNothing);
    expect(find.textContaining('00.125'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('logs open at the newest entry and put it below older entries', (
    tester,
  ) async {
    final source = DashboardSeries(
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
    );
    await _show(tester, 'logs', source);
    final first = find.text('first message');
    final last = find.text('last message');
    expect(
      tester.getTopLeft(last).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
    expect(tester.getBottomLeft(last).dy, greaterThan(230));

    await _show(tester, 'logs', source, showTime: false);
    expect(find.textContaining('device.log'), findsNWidgets(2));
    expect(find.textContaining(_zone(_start)), findsNothing);

    await _show(tester, 'logs', source, showSource: false);
    expect(find.textContaining('device.log'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsNWidgets(2));

    await _show(tester, 'logs', source, showTime: false, showSource: false);
    expect(find.textContaining('device.log'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsNothing);
    expect(find.text('Информация'), findsOneWidget);
    expect(
      tester.getTopLeft(last).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
  });

  testWidgets('logs color localized severity separately from row metadata', (
    tester,
  ) async {
    const labels = {
      'DEBUG': 'Отладка',
      'Info': 'Информация',
      'warning': 'Предупреждение',
      'Error': 'Ошибка',
      'Critical': 'Критическая ошибка',
    };
    final usedColors = <Color?>{};
    for (final MapEntry(key: level, value: label) in labels.entries) {
      await _show(
        tester,
        'logs',
        DashboardSeries(
          unitIoUuid: 'log',
          name: 'device.log',
          points: [
            DashboardPoint(
              time: _start,
              value: {'level': level, 'text': 'Event'},
            ),
          ],
        ),
      );
      final caption = tester.widget<Text>(find.textContaining(' · $label'));
      final spans = (caption.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(caption.style!.color, workspaceSecondary);
      expect(spans.first.text, contains('${_zone(_start)} · device.log'));
      expect(spans.first.style, isNull);
      expect(spans.last.text, label);
      expect(spans.last.style!.color, logLevelColor(level));
      usedColors.add(spans.last.style!.color);
    }
    expect(usedColors, hasLength(labels.length));
  });
}

final _start = DateTime.utc(2026, 1, 10);
const _lowColor = Color(0xFF0000FF);
const _highColor = Color(0xFFFF0000);
const _gradient = DashboardColors(start: '#0000FF', end: '#FF0000');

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
  bool showTime = true,
  bool showSource = true,
  List<DashboardSeries> additionalSources = const [],
  DashboardColors? colors,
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
          series: [source, ...additionalSources],
          language: 'ru',
          statistic: statistic,
          minimum: minimum,
          maximum: maximum,
          start: start,
          end: end,
          showTime: showTime,
          showSource: showSource,
          colors: colors,
        ),
      ),
    ),
  ),
);
