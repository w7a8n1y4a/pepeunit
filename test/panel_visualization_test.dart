import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_values.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_image.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';
import 'package:pepeunit_client/features/units/unit_panels.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';

void main() {
  testWidgets('automatic colors depend on the panel and keep series distinct', (
    tester,
  ) async {
    DashboardSeries series(String uuid, int value) => DashboardSeries(
      unitIoUuid: uuid,
      name: uuid,
      points: [DashboardPoint(time: _start, value: value)],
    );
    final first = series('a', 12);
    final second = series('b', 42);
    final fromFirst = dashboardPaletteOffset(
      '00000000-0000-4000-8000-000000000001',
    );
    final fromSecond = dashboardPaletteOffset(
      '00000001-0000-4000-8000-000000000001',
    );
    Color? colorOf(String value) =>
        tester.widget<Text>(find.text(value)).style?.color;

    await _show(
      tester,
      'stat',
      first,
      paletteOffset: fromFirst,
      additionalSources: [second],
    );
    final firstColor = colorOf('12');
    expect(firstColor, isNot(colorOf('42')));

    await _show(
      tester,
      'stat',
      first,
      paletteOffset: fromSecond,
      additionalSources: [second],
    );
    expect(colorOf('12'), isNot(firstColor));
    expect(colorOf('12'), isNot(colorOf('42')));

    await _show(
      tester,
      'stat',
      first,
      paletteOffset: fromSecond,
      colors: const DashboardColors(start: '#123456'),
    );
    expect(colorOf('12'), const Color(0xFF123456));
  });

  testWidgets(
    'dense heatmaps inspect a bucket without a widget for every cell',
    (tester) async {
      final series = [
        for (var row = 0; row < 24; row++)
          DashboardSeries(
            unitIoUuid: 'row-$row',
            name: 'Container $row',
            points: [
              for (var minute = 0; minute <= 360; minute++)
                DashboardPoint(
                  time: _start.add(Duration(minutes: minute)),
                  value: row > 0
                      ? row
                      : switch (minute) {
                          0 => 8,
                          1 => 24,
                          _ => null,
                        },
                ),
            ],
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 720,
                height: 350,
                child: PanelVisualization(
                  type: 'series-heatmap',
                  language: 'en',
                  unit: 'By',
                  series: series,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byType(Tooltip).evaluate().length, lessThanOrEqualTo(24));
      final label = tester.getRect(find.text('Container 0'));
      final firstBucket = Offset(label.right + 1, label.center.dy);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: Offset.zero);
      await pointer.moveTo(firstBucket);
      await tester.pump();
      expect(find.textContaining('24 B'), findsOneWidget);

      await pointer.moveTo(firstBucket.translate(100, 0));
      await tester.pump();
      expect(find.textContaining('No data'), findsOneWidget);
      await pointer.removePointer();
      await tester.pump();
      expect(find.textContaining('No data'), findsNothing);

      await tester.tapAt(firstBucket);
      await tester.pump();
      expect(find.textContaining('24 B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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

  test('dashboard structured text indents JSON and YAML while leaving plain text literal', () {
    const yaml = 'state: {count: 2, filters: [cold, warm]}';
    expect(
      dashboardStructuredText({
        'state': [1, true],
      }),
      contains('\n        1,'),
    );
    expect(
      dashboardStructuredText('{state: {count: 2, filters: [cold, warm]}}'),
      'state:\n  count: 2\n  filters:\n    - cold\n    - warm',
    );
    expect(dashboardStructuredText(yaml), contains('\n  count: 2'));
    expect(dashboardStructuredText('Comment: keep this literal'), isNull);
    expect(dashboardStructuredText('<Invalid YAML> [abc]'), isNull);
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

  testWidgets('live PNGs release old frames from the image cache', (
    tester,
  ) async {
    const orange =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGO4UyH3HwAGGAJyCfthngAAAABJRU5ErkJggg==';
    const yellow =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4/5XhPwAH3wL07Eii7AAAAABJRU5ErkJggg==';
    final cache = PaintingBinding.instance.imageCache;

    Future<MemoryImage> show(Object png) async {
      final provider = await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: DashboardImage(value: png, language: 'en'),
          ),
        );
        final image = find.byType(Image);
        final provider = tester.widget<Image>(image).image as MemoryImage;
        await precacheImage(provider, tester.element(image));
        return provider;
      });
      await tester.pump();
      expect(cache.statusForKey(provider!).keepAlive, isTrue);
      return provider;
    }

    final first = await show(orange);
    final unchanged = await show({'image': orange, 'status': 'ready'});
    expect(unchanged, same(first));
    final second = await show(yellow);
    expect(cache.statusForKey(first).untracked, isTrue);
    final third = await show(orange);
    expect(cache.statusForKey(second).untracked, isTrue);

    await tester.pumpWidget(const SizedBox());
    expect(cache.statusForKey(third).untracked, isTrue);
  });

  testWidgets('image visualization decodes the selected JPEG format', (
    tester,
  ) async {
    const progressiveJpeg =
        '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRof'
        'Hh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wgALCAADAAQBAREA/8QAFAAB'
        'AAAAAAAAAAAAAAAAAAAABv/aAAgBAQAAAAEr/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgB'
        'AQABBQJ//8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQAGPwJ//8QAFBABAAAAAAAAAAAA'
        'AAAAAAAAAP/aAAgBAQABPyF//9oACAEBAAAAEP8A/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/a'
        'AAgBAQABPxB//9k=';
    final series = [
      DashboardSeries(
        unitIoUuid: 'camera',
        name: 'Image',
        dataType: 'string',
        points: [DashboardPoint(time: _start, value: progressiveJpeg)],
      ),
    ];
    Widget show(DashboardImageFormat format) => MaterialApp(
      home: PanelVisualization(
        type: 'image',
        series: series,
        language: 'en',
        imageFormat: format,
      ),
    );

    await tester.pumpWidget(show(DashboardImageFormat.png));
    expect(find.text('Expected a Base64 PNG'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.pumpWidget(show(DashboardImageFormat.jpeg));
      final image = find.byType(Image);
      await precacheImage(
        tester.widget<Image>(image).image,
        tester.element(image),
        onError: (error, _) => fail('JPEG decoder error: $error'),
      );
    });
    await tester.pump();
    expect(find.text('Expected a Base64 JPEG'), findsNothing);
    final rawImage = tester.widget<RawImage>(
      find.descendant(of: find.byType(Image), matching: find.byType(RawImage)),
    );
    expect(rawImage.image?.width, 4);
    expect(rawImage.image?.height, 3);

    await tester.pumpWidget(show(DashboardImageFormat.png));
    expect(find.byType(Image), findsNothing);
    expect(find.text('Expected a Base64 PNG'), findsOneWidget);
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
    Shader? gradient;
    expect(
      (Canvas canvas) => plot.painter.paint(canvas, plot.size),
      paints..everything((method, arguments) {
        if (method == #drawCircle) colors.add((arguments[2] as Paint).color);
        if (method == #drawPath) {
          gradient ??= (arguments[1] as Paint).shader;
        }
        return true;
      }),
    );
    expect(gradient, isNotNull);
    expect(gradient!.debugDisposed, isTrue);
    expect(colors, [_lowColor, _highColor]);
  });

  testWidgets('an unchanged series reuses plot data across parent rebuilds', (
    tester,
  ) async {
    const colors = DashboardColors(start: '#12AB34');
    final source = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'Counter',
      points: [
        DashboardPoint(time: _start.add(const Duration(minutes: 1)), value: 5),
        DashboardPoint(time: _start, value: 1),
      ],
    );

    await _show(tester, 'timeseries', source, colors: colors);
    final first = _paintedPlot(tester).painter;
    await _show(tester, 'timeseries', source, colors: colors);
    final unchanged = _paintedPlot(tester).painter;
    expect(unchanged.shouldRepaint(first), isFalse);

    final updated = DashboardSeries(
      unitIoUuid: 'counter',
      name: 'Counter',
      points: [
        ...source.points,
        DashboardPoint(time: _start, value: -1000),
      ],
    );
    await _show(tester, 'timeseries', updated, colors: colors);
    expect(_paintedPlot(tester).painter.shouldRepaint(unchanged), isTrue);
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
    expect(find.textContaining(_localTime(_start)), findsOneWidget);

    await _show(
      tester,
      'table',
      source,
      showTime: false,
      showSource: false,
      width: 200,
    );
    expect(find.textContaining('Output counter'), findsNothing);
    expect(find.textContaining(_localTime(_start)), findsNothing);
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
    expect(find.textContaining(_localTime(_start)), findsNothing);

    await _show(tester, 'text', source, showSource: false);
    expect(find.text('Output counter'), findsNothing);
    expect(find.textContaining(_localTime(_start)), findsOneWidget);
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
    expect(find.textContaining(_localTime(_start)), findsNothing);
    expect(find.text('54'), findsOneWidget);
    expect(find.text('87'), findsOneWidget);
  });

  testWidgets(
    'table and text display structured values with preserved indentation',
    (tester) async {
      final json = DashboardSeries(
        unitIoUuid: 'input',
        name: 'JSON',
        points: [
          DashboardPoint(
            time: _start,
            value: {
              'state': [1, true],
            },
          ),
        ],
      );
      final yaml = DashboardSeries(
        unitIoUuid: 'yaml',
        name: 'YAML',
        points: [DashboardPoint(time: _start, value: '{state: [cold, warm]}')],
      );
      for (final (source, formatted) in [
        (json, '{\n    "state": [\n        1,\n        true\n    ]\n}'),
        (yaml, 'state:\n  - cold\n  - warm'),
      ]) {
        for (final type in ['table', 'text']) {
          await _show(tester, type, source, showSource: false, showTime: false);
          final rendered = find.byWidgetPredicate(
            (widget) => widget is Text && widget.data == formatted,
          );
          expect(rendered, findsOneWidget);
          expect(
            tester.widget<Text>(rendered).style?.fontFamily,
            'JetBrains Mono',
          );
        }
      }
    },
  );

  testWidgets('wide time series give optional statistics their own column', (
    tester,
  ) async {
    final source = DashboardSeries(
      unitIoUuid: 'input',
      name: 'Input counter',
      points: [
        DashboardPoint(time: _start, value: 3),
        DashboardPoint(time: _start.add(const Duration(seconds: 10)), value: 8),
        DashboardPoint(time: _start.add(const Duration(seconds: 20)), value: 4),
      ],
    );
    await _show(tester, 'timeseries', source, width: 640);
    final plot = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == source.name,
    );
    final name = find.text(source.name);
    expect(
      tester.getTopLeft(name).dx,
      greaterThan(tester.getTopRight(plot).dx),
    );
    expect(find.text('Мин.'), findsOneWidget);
    expect(find.text('Посл.'), findsOneWidget);
    expect(find.text('Макс.'), findsOneWidget);
    for (final value in ['3', '4', '8']) {
      expect(find.text(value), findsOneWidget);
    }
    await _show(tester, 'timeseries', source, width: 640, showSource: false);
    expect(find.text('Мин.'), findsNothing);
    expect(name, findsNothing);
    await _show(tester, 'timeseries', source, width: 165, height: 85);
    expect(find.text('Мин.'), findsNothing);
    expect(tester.getSize(plot).height, greaterThan(60));
    expect(tester.takeException(), isNull);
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

  testWidgets(
    'gauges keep values legible and put available space into tracks',
    (tester) async {
      final first = DashboardSeries(
        unitIoUuid: 'first',
        name: 'First counter',
        points: [DashboardPoint(time: _start, value: 21)],
      );
      final second = DashboardSeries(
        unitIoUuid: 'second',
        name: 'Second counter',
        points: [DashboardPoint(time: _start, value: 69)],
      );
      await _show(
        tester,
        'gauge',
        first,
        width: 180,
        height: 95,
        showSource: false,
        colors: _gradient,
      );
      expect(tester.widget<Text>(find.text('21')).style!.color, Colors.white);

      await _show(
        tester,
        'bargauge',
        first,
        width: 640,
        height: 320,
        showSource: false,
        additionalSources: [second],
      );
      final bars = find.byType(LinearProgressIndicator);
      final firstBar = tester.getRect(bars.at(0));
      final secondBar = tester.getRect(bars.at(1));
      expect(firstBar.width, greaterThan(480));
      expect(secondBar.center.dy - firstBar.center.dy, greaterThan(135));
      expect(tester.takeException(), isNull);
    },
  );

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
    expect(find.text(_zone(_start)), findsNothing);
    expect(find.text('readings [0]'), findsOneWidget);
    expect(find.text('readings [1]'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('readings [0]')).style!.fontSize,
      lessThanOrEqualTo(13),
    );

    await _show(tester, 'histogram', source);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == 'Число отсчётов',
      ),
      findsOneWidget,
    );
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
    expect(find.text(_zone(instant)), findsNothing);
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
              'create_datetime': '2026-01-10T00:00:40.125Z',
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
    final first = find.textContaining('first message');
    final last = find.textContaining('last message');
    expect(
      tester.getTopLeft(last).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
    expect(tester.getBottomLeft(last).dy, greaterThan(230));
    expect(find.textContaining(_zone(_start)), findsNothing);
    expect(find.textContaining('.125'), findsNothing);

    await _show(tester, 'logs', source, showTime: false);
    expect(find.textContaining('device.log'), findsNWidgets(2));
    expect(find.textContaining(_zone(_start)), findsNothing);

    await _show(tester, 'logs', source, showSource: false);
    expect(find.textContaining('device.log'), findsNothing);
    expect(
      find.textContaining(_localTime(_start).split(' ').first),
      findsNWidgets(2),
    );
    expect(find.textContaining(_zone(_start)), findsNothing);

    await _show(tester, 'logs', source, showTime: false, showSource: false);
    expect(find.textContaining('device.log'), findsNothing);
    expect(find.textContaining(_zone(_start)), findsNothing);
    expect(find.textContaining('Инфо  last message'), findsOneWidget);
    expect(
      tester.getTopLeft(last).dy,
      greaterThan(tester.getTopLeft(first).dy),
    );
  });

  testWidgets('logs use event times and assign legacy times per batch', (
    tester,
  ) async {
    Map<String, String> entry(String text, [String? time]) => {
      'level': 'Info',
      'text': text,
      'create_datetime': ?time,
    };
    DateTime at(int seconds) => _start.add(Duration(seconds: seconds));
    final legacy = jsonEncode([
      entry('Missing time'),
      entry('Invalid format', 'not a date'),
      entry('Old zero clock', '1970-01-01T00:00:42Z'),
      entry('Invalid calendar day', '2026-02-30T00:00:00Z'),
    ]);
    final points = [
      DashboardPoint(
        time: at(1),
        value: [
          entry('Normalized time', '2026-01-10T00:00:22Z'),
          entry('Offset event', '2026-01-10T03:00:04.500+03:00'),
          entry('Tied event', '2026-01-10T00:00:04.500Z'),
          entry('Naive UTC event', '2026-01-10 00:00:09'),
        ],
      ),
      DashboardPoint(time: at(20), value: legacy),
    ];
    Future<void> show(List<DashboardPoint> points) => _show(
      tester,
      'logs',
      DashboardSeries(unitIoUuid: 'log', name: 'device.log', points: points),
      showSource: false,
      height: 450,
    );
    Finder row(String text, int seconds) =>
        find.text('${_localTime(at(seconds))}  Инфо  $text');

    await show(points);
    final order = [
      row('Offset event', 4),
      row('Tied event', 4),
      row('Naive UTC event', 9),
      row('Missing time', 20),
      row('Invalid format', 21),
      row('Normalized time', 22),
      row('Old zero clock', 22),
      row('Invalid calendar day', 23),
    ];
    void expectOrder(List<Finder> rows) {
      var previous = double.negativeInfinity;
      for (final row in rows) {
        expect(row, findsOneWidget);
        final top = tester.getTopLeft(row).dy;
        expect(top, greaterThan(previous));
        previous = top;
      }
    }

    expectOrder(order);
    await show([...points, DashboardPoint(time: at(120), value: legacy)]);
    expectOrder([
      ...order,
      row('Missing time', 120),
      row('Invalid format', 121),
      row('Old zero clock', 122),
      row('Invalid calendar day', 123),
    ]);
  });

  testWidgets('logs color localized severity separately from row metadata', (
    tester,
  ) async {
    const labels = {
      'DEBUG': 'Отладка',
      'Info': 'Инфо',
      'warning': 'Предупр.',
      'Error': 'Ошибка',
      'Critical': 'Крит.',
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
      final caption = tester.widget<Text>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.textSpan?.toPlainText().contains('$label  Event') == true,
        ),
      );
      expect(find.byType(SelectionArea), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);
      final [meta, severity, message] = (caption.textSpan! as TextSpan)
          .children!
          .cast<TextSpan>();
      expect(meta.text, contains('${_localTime(_start)} · device.log'));
      expect(meta.style!.color, workspaceSecondary);
      expect(severity.text!.trim(), label);
      expect(severity.style!.color, logLevelColor(level));
      expect(message.text, 'Event');
      usedColors.add(severity.style!.color);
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

String _localTime(DateTime instant) {
  final time = instant.toLocal();
  String pad(int number) => number.toString().padLeft(2, '0');
  return '${pad(time.day)}.${pad(time.month)}.${time.year} '
      '${pad(time.hour)}:${pad(time.minute)}:${pad(time.second)}';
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
  double height = 245,
  double? minimum,
  double? maximum,
  DateTime? start,
  DateTime? end,
  TextScaler scaler = TextScaler.noScaling,
  bool showTime = true,
  bool showSource = true,
  List<DashboardSeries> additionalSources = const [],
  DashboardColors? colors,
  int paletteOffset = 0,
}) => tester.pumpWidget(
  MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: child!,
    ),
    home: Scaffold(
      body: SizedBox(
        width: width,
        height: height,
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
          paletteOffset: paletteOffset,
        ),
      ),
    ),
  ),
);
