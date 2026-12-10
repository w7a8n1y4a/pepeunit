part of 'panel_visualization.dart';

typedef _PlotLayout = ({Rect rect, List<double> yValues});

_PlotLayout _plotLayout(
  Size size,
  _ChartData data,
  String? fontFamily,
  TextScaler scaler,
) {
  final labelSize = scaler.scale(_chartAxisSize);
  final top = math.min(labelSize * .8, size.height * .25);
  final bottom = math.max(
    top + 1,
    size.height - math.min(labelSize + 13, size.height * .4),
  );
  final divisions = ((bottom - top) / (labelSize + 16)).floor().clamp(1, 6);
  final yValues = switch (data.mode) {
    _PlotMode.histogram => _countTicks(data.y.max.toInt(), divisions),
    _PlotMode.hourly => [
      for (var hour = 0; hour <= 24; hour += divisions > 4 ? 4 : 6)
        hour.toDouble(),
    ],
    _ => _valueTicks(data.y, divisions),
  };
  var maximumWidth = 0.0;
  for (final value in yValues) {
    final label = _chartText(data.yLabel(value), fontFamily, scaler);
    maximumWidth = math.max(maximumWidth, label.width);
    label.dispose();
  }
  final left = math.min(maximumWidth + 12, size.width * .44);
  return (
    rect: Rect.fromLTRB(left, top, math.max(left + 1, size.width - 12), bottom),
    yValues: yValues,
  );
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.data,
    required this.layout,
    required this.fontFamily,
    required this.scaler,
    required this.colors,
  });

  final _ChartData data;
  final _PlotLayout layout;
  final String? fontFamily;
  final TextScaler scaler;
  final _PlotColors? colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 40 || size.height < 26) return;
    final rect = layout.rect;
    _drawAxes(canvas, size, rect);
    canvas.save();
    canvas.clipRect(rect);
    final width = (rect.width / 11).round().clamp(4, 48);
    switch (data.mode) {
      case _PlotMode.line:
        final shader = switch (colors) {
          _PlotColors(:final start, end: final end?) => LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [start, end],
          ).createShader(rect),
          _ => null,
        };
        for (final series in data.series) {
          _drawLine(canvas, rect, series, shader);
        }
      case _PlotMode.scatter:
        for (final series in data.series) {
          final paint = Paint();
          for (final point in series.points) {
            final y = point.y!;
            paint.color = _valueColor(y, series.color);
            canvas.drawCircle(_point(rect, point.x, y), 3.2, paint);
          }
        }
      case _PlotMode.bars:
        _drawBars(canvas, rect, width);
      case _PlotMode.histogram:
        _drawBars(canvas, rect, data.bins);
      case _PlotMode.candles:
        _drawCandles(canvas, rect, width);
      case _PlotMode.heat:
        _drawHeat(canvas, rect, width);
      case _PlotMode.hourly:
        _drawHourly(canvas, rect);
    }
    canvas.restore();
  }

  void _drawAxes(Canvas canvas, Size size, Rect rect) {
    final grid = Paint()..color = workspaceBorder.withValues(alpha: .70);
    final axis = Paint()..color = workspaceSecondary.withValues(alpha: .5);
    var lowerLabelEdge = double.infinity;
    for (final value in layout.yValues) {
      final y = rect.bottom - rect.height * data.y.fraction(value);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
      final text = _chartText(
        data.yLabel(value),
        fontFamily,
        scaler,
        width: rect.left - 7,
      );
      final labelTop = y - text.height / 2;
      if (labelTop + text.height + 3 <= lowerLabelEdge) {
        text.paint(
          canvas,
          Offset(math.max(0, rect.left - text.width - 7), labelTop),
        );
        lowerLabelEdge = labelTop;
      }
      text.dispose();
    }
    _drawXAxis(
      canvas,
      size,
      rect,
      range: data.x,
      label: data.xLabel,
      fontFamily: fontFamily,
      scaler: scaler,
      calendar: data.xCalendar,
      dayOnly: data.mode == _PlotMode.hourly,
      histogramBins: data.bins,
      grid: grid,
    );
    canvas.drawLine(rect.topLeft, rect.bottomLeft, axis);
    canvas.drawLine(rect.bottomLeft, rect.bottomRight, axis);
  }

  void _drawLine(
    Canvas canvas,
    Rect rect,
    _ChartSeries series,
    Shader? shader,
  ) {
    final paint = Paint()
      ..color = colors?.start ?? series.color
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2;
    final path = Path();
    final dots = Paint();
    Offset? last;
    var segmentLength = 0;
    for (final point in series.points) {
      final y = point.y;
      if (y == null) {
        if (segmentLength == 1) canvas.drawCircle(last!, 3.4, dots);
        last = null;
        segmentLength = 0;
        continue;
      }
      final offset = _point(rect, point.x, y);
      if (last == null) {
        dots.color = _valueColor(y, series.color);
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
      segmentLength++;
      last = offset;
    }
    if (segmentLength == 1) canvas.drawCircle(last!, 3.4, dots);
    canvas.drawPath(path, paint);
  }

  void _drawBars(Canvas canvas, Rect rect, int bins) {
    final dx = rect.width / bins;
    final histogram = data.mode == _PlotMode.histogram;
    final inset = histogram ? .025 : .1;
    final barWidth = dx * (1 - 2 * inset) / data.series.length;
    final baseline = _point(
      rect,
      data.x.min,
      0.0.clamp(data.y.min, data.y.max),
    ).dy;
    for (final (index, series) in data.series.indexed) {
      final values = histogram
          ? series.points.map((point) => point.y).toList()
          : _means(series.points, data.x, bins);
      final defaultColor = series.color.withValues(alpha: .82);
      final paint = Paint();
      for (final (slot, value) in values.indexed) {
        if (value == null) continue;
        final x = rect.left + dx * (slot + inset) + barWidth * index;
        final y = _point(rect, 0, value).dy;
        if (y == baseline) continue;
        paint.color = _valueColor(value, defaultColor);
        canvas.drawRect(
          Rect.fromLTRB(
            x,
            math.min(y, baseline),
            x + math.max(0.5, barWidth - 0.5),
            math.max(y, baseline),
          ),
          paint,
        );
      }
    }
  }

  void _drawCandles(Canvas canvas, Rect rect, int bins) {
    final dx = rect.width / bins;
    final candleWidth = dx * 0.76 / data.series.length;
    for (final (index, series) in data.series.indexed) {
      final ranges = List<_Candle?>.filled(bins, null);
      for (final point in series.points) {
        final y = point.y;
        if (y == null || !data.x.contains(point.x)) continue;
        final slot = data.x.bin(point.x, bins);
        final candle = ranges[slot];
        if (candle == null) {
          ranges[slot] = _Candle(y);
        } else {
          candle.push(y);
        }
      }
      final paint = Paint();
      for (final (slot, range) in ranges.indexed) {
        if (range == null) continue;
        final left = rect.left + dx * (slot + 0.12) + candleWidth * index;
        final center = left + candleWidth / 2;
        final open = _point(rect, 0, range.open).dy;
        final close = _point(rect, 0, range.close).dy;
        final high = _point(rect, 0, range.high).dy;
        final low = _point(rect, 0, range.low).dy;
        final body = Rect.fromLTRB(
          left,
          math.min(open, close),
          left + math.max(0.8, candleWidth * .85),
          math.max(open, close) + .8,
        );
        paint.color = _valueColor(range.close, series.color);
        canvas.drawLine(Offset(center, high), Offset(center, low), paint);
        paint.style = range.close < range.open
            ? PaintingStyle.stroke
            : PaintingStyle.fill;
        canvas.drawRect(body, paint);
        paint.style = PaintingStyle.fill;
      }
    }
  }

  void _drawHeat(Canvas canvas, Rect rect, int xBins) {
    final yBins = (rect.height / 9).round().clamp(4, 24);
    final counts = List<int>.filled(xBins * yBins, 0);
    var peak = 0;
    for (final series in data.series) {
      for (final point in series.points) {
        final y = point.y;
        if (y == null || !data.x.contains(point.x) || !data.y.contains(y)) {
          continue;
        }
        final cell = data.x.bin(point.x, xBins) * yBins + data.y.bin(y, yBins);
        counts[cell]++;
        peak = math.max(peak, counts[cell]);
      }
    }
    if (peak == 0) return;
    final dx = rect.width / xBins;
    final dy = rect.height / yBins;
    final palette = colors;
    final tint = palette?.start ?? _seriesColors.first;
    final paint = Paint();
    for (final (index, count) in counts.indexed) {
      if (count == 0) continue;
      final x = rect.left + dx * (index ~/ yBins);
      final y = rect.bottom - dy * (index % yBins + 1);
      final fraction = count / peak;
      paint.color = palette?.end == null
          ? tint.withValues(alpha: .18 + .78 * math.sqrt(fraction))
          : palette!.at(fraction);
      canvas.drawRect(
        Rect.fromLTWH(x, y, math.max(.5, dx - 1), math.max(.5, dy - 1)),
        paint,
      );
    }
  }

  void _drawHourly(Canvas canvas, Rect rect) {
    final values = <(DateTime, int), _Mean>{};
    for (final series in data.series) {
      for (final point in series.points) {
        final y = point.y;
        if (y == null || !data.x.contains(point.x)) continue;
        final time = _localAt(point.x);
        final slot = (DateTime(time.year, time.month, time.day), time.hour);
        (values[slot] ??= _Mean()).push(y);
      }
    }
    final domain = data.colorRange!;
    final palette = colors;
    final low = palette?.end == null
        ? (palette?.start ?? _seriesColors.first).withValues(alpha: .24)
        : palette!.start;
    final high = palette?.end ?? palette?.start ?? _seriesColors[1];
    final paint = Paint();
    for (final entry in values.entries) {
      final (day, row) = entry.key;
      final nextDay = DateTime(day.year, day.month, day.day + 1);
      final left = _point(rect, _millis(day), row.toDouble());
      final right = _point(rect, _millis(nextDay), row + 1.0);
      paint.color = Color.lerp(
        low,
        high,
        domain.fraction(entry.value.value).clamp(0, 1),
      )!;
      canvas.drawRect(
        Rect.fromLTRB(
          left.dx,
          right.dy,
          math.max(left.dx + .5, right.dx - 1),
          left.dy,
        ),
        paint,
      );
    }
  }

  Color _valueColor(double value, Color fallback) =>
      colors?.at(data.y.fraction(value)) ?? fallback;

  Offset _point(Rect rect, double x, double y) => Offset(
    rect.left + data.x.fraction(x).clamp(-1000, 1000) * rect.width,
    rect.bottom - data.y.fraction(y).clamp(-1000, 1000) * rect.height,
  );

  @override
  bool shouldRepaint(_ChartPainter old) =>
      data != old.data ||
      layout.rect != old.layout.rect ||
      fontFamily != old.fontFamily ||
      scaler != old.scaler ||
      colors != old.colors;
}

List<double> _valueTicks(_Range range, int divisions) {
  final desired = range.width / divisions;
  if (!desired.isFinite || desired == 0) return [range.min, range.max];
  final base = math.pow(10, (math.log(desired) / math.ln10).floor()).toDouble();
  if (base == 0) return [range.min, range.max];
  final step =
      [
        1.0,
        2.0,
        2.5,
        5.0,
        10.0,
      ].firstWhere((factor) => base * factor >= desired, orElse: () => 10) *
      base;
  if (!step.isFinite) return [range.min, range.max];
  final first = (range.min / step).ceilToDouble();
  final last = (range.max / step).floorToDouble();
  final ticks = [
    for (
      var index = 0;
      index <= divisions + 1 && first + index <= last;
      index++
    )
      (first + index) * step,
  ];
  return ticks.length < 2 ? [range.min, range.max] : ticks;
}

void _drawXAxis(
  Canvas canvas,
  Size size,
  Rect rect, {
  required _Range range,
  required String Function(double) label,
  required String? fontFamily,
  required TextScaler scaler,
  required bool calendar,
  required Paint grid,
  bool dayOnly = false,
  int histogramBins = 0,
}) {
  final spacing = scaler.scale(_chartAxisSize) * (calendar ? 6.4 : 4.8);
  final divisions = (rect.width / spacing).floor().clamp(1, 8);
  final binStep = (histogramBins / divisions).ceil();
  final values = switch (histogramBins) {
    > 0 => [
      for (var bin = 0; bin < histogramBins; bin += binStep)
        range.at(bin / histogramBins),
      range.max,
    ],
    _ when calendar => _timeTicks(range, divisions, dayOnly: dayOnly),
    _ => _valueTicks(range, divisions),
  };
  var previousRight = -12.0;
  String? previousLabel;
  for (final value in values) {
    final x = rect.left + rect.width * range.fraction(value).clamp(0, 1);
    canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), grid);
    final caption = label(value);
    if (caption == previousLabel) continue;
    final text = _chartText(caption, fontFamily, scaler, width: size.width);
    final left = (x - text.width / 2).clamp(
      0,
      math.max(0, size.width - text.width),
    );
    if (left >= previousRight + 10) {
      text.paint(canvas, Offset(left.toDouble(), rect.bottom + 6));
      previousRight = left + text.width;
      previousLabel = caption;
    }
    text.dispose();
  }
}

List<double> _countTicks(int count, int divisions) {
  final step = math.max(1, (count / divisions).ceil());
  return [for (var value = 0; value <= count; value += step) value.toDouble()];
}

class _Mean {
  int count = 0;
  double value = 0;

  void push(double next) {
    count++;
    value = value * ((count - 1) / count) + next / count;
  }
}

List<double?> _means(List<_PlotPoint> points, _Range range, int bins) {
  final values = List<_Mean?>.filled(bins, null);
  for (final point in points) {
    final y = point.y;
    if (y == null || !range.contains(point.x)) continue;
    final slot = range.bin(point.x, bins);
    (values[slot] ??= _Mean()).push(y);
  }
  return values.map((mean) => mean?.value).toList();
}

class _Candle {
  _Candle(this.open) : close = open, low = open, high = open;

  final double open;
  double close;
  double low;
  double high;

  void push(double value) {
    close = value;
    low = math.min(low, value);
    high = math.max(high, value);
  }
}

TextPainter _chartText(
  String text,
  String? fontFamily,
  TextScaler scaler, {
  double width = double.infinity,
  Color color = workspaceSecondary,
}) {
  return TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: _chartAxisSize,
        fontFamily: fontFamily,
        fontWeight: FontWeight.w500,
      ),
    ),
    maxLines: 1,
    ellipsis: '…',
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout(maxWidth: math.max(0, width));
}

class _Gauges extends StatelessWidget {
  const _Gauges({
    required this.series,
    required this.language,
    required this.minimum,
    required this.maximum,
    required this.circular,
    required this.showSource,
    required this.colors,
  });

  final List<_PlotSeries> series;
  final String language;
  final double? minimum;
  final double? maximum;
  final bool circular;
  final bool showSource;
  final _PlotColors? colors;

  @override
  Widget build(BuildContext context) {
    final values = [
      for (final source in series)
        if (source.number(source.points.last.value) case final value?)
          (source: source, value: value),
    ];
    if (values.isEmpty) {
      return _PlotMessage(
        localized(
          language,
          'Нужны числовые значения',
          'Numeric values are required',
        ),
      );
    }
    return ListView.separated(
      primary: false,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      itemCount: values.length,
      separatorBuilder: (context, index) => const Divider(height: 12),
      itemBuilder: (context, index) {
        final entry = values[index];
        final source = entry.source;
        final value = entry.value;
        final bounds = source.bounds(minimum, maximum);
        final fraction = bounds.fraction(value).clamp(0.0, 1.0);
        final color = colors?.at(fraction) ?? source.color;
        final label = source.displayValue(value, language);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              showSource ? '${source.name} · $label' : label,
              style: TextStyle(color: color, fontSize: _chartValueSize),
            ),
            const SizedBox(height: 5),
            if (circular)
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = math.min(160.0, constraints.maxWidth);
                  return Center(
                    child: CustomPaint(
                      size: Size(width, width / 2 + 5),
                      painter: _GaugePainter(fraction, color),
                    ),
                  );
                },
              )
            else
              LinearProgressIndicator(
                value: fraction,
                minHeight: 8,
                backgroundColor: workspaceBorder,
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            const SizedBox(height: 4),
            Row(
              spacing: 8,
              children: [
                for (final (index, limit) in [bounds.min, bounds.max].indexed)
                  Expanded(
                    child: Text(
                      source.displayValue(limit, language),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: index == 0 ? TextAlign.start : TextAlign.end,
                      style: const TextStyle(
                        fontSize: _chartAxisSize,
                        color: workspaceSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter(this.fraction, this.color);

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width / 2, size.height) - 5;
    if (radius <= 0) return;
    final arc = Rect.fromCircle(
      center: Offset(size.width / 2, size.height - 4),
      radius: radius,
    );
    final paint = Paint()
      ..color = workspaceBorder
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6;
    canvas.drawArc(arc, math.pi, math.pi, false, paint);
    paint.color = color;
    canvas.drawArc(arc, math.pi, fraction * math.pi, false, paint);
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      fraction != old.fraction || color != old.color;
}

class _PieChart extends StatelessWidget {
  const _PieChart({
    required this.series,
    required this.language,
    required this.showSource,
  });

  final List<_PlotSeries> series;
  final String language;
  final bool showSource;

  @override
  Widget build(BuildContext context) {
    final values = [
      for (final source in series)
        ..._pieValues(
          source,
          showSource: showSource,
          multipleSources: series.length > 1,
        ),
    ];
    if (values.isEmpty) {
      return _PlotMessage(
        localized(
          language,
          'Нужны числовые значения',
          'Numeric values are required',
        ),
      );
    }
    final units = values.map((entry) => entry.unit ?? '').toSet();
    if (units.length > 1) {
      return _PlotMessage(
        localized(
          language,
          'Выберите источники в одной единице',
          'Choose sources with the same unit',
        ),
      );
    }
    if (values.any((entry) => entry.value < 0)) {
      return _PlotMessage(
        localized(
          language,
          'Нужны неотрицательные значения',
          'Values must be nonnegative',
        ),
      );
    }
    final largest = values.fold<num>(
      0.0,
      (max, entry) => math.max(max, entry.value),
    );
    if (largest <= 0) {
      return _PlotMessage(
        localized(
          language,
          'Нужны положительные значения',
          'Positive values are required',
        ),
      );
    }
    final total = values.fold(0.0, (sum, entry) => sum + entry.value / largest);
    final slices = [
      for (final (index, entry) in values.indexed)
        (
          part: (entry.value / largest) / total,
          color: _seriesColors[index % _seriesColors.length],
        ),
    ];
    final chart = CustomPaint(
      painter: _PiePainter(slices),
      size: Size.infinite,
    );
    final legend = ListView.builder(
      primary: false,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      itemCount: values.length,
      itemBuilder: (context, index) {
        final row = values[index];
        final value = dashboardNumberLabel(
          row.value,
          unit: row.unit,
          language: language,
        );
        final part = dashboardNumberLabel(
          slices[index].part * 100,
          language: language,
        );
        return Text(
          [?row.label, '$value ($part%)'].join(' · '),
          style: TextStyle(
            color: slices[index].color,
            fontSize: _chartLabelSize,
          ),
        );
      },
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 255) {
          return Row(
            children: [
              Expanded(child: chart),
              Expanded(child: legend),
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: chart),
            Expanded(child: legend),
          ],
        );
      },
    );
  }
}

typedef _PieValue = ({String? label, num value, String? unit});

Iterable<_PieValue> _pieValues(
  _PlotSeries source, {
  required bool showSource,
  required bool multipleSources,
}) sync* {
  final latest = _structuredValue(source.points.last.value);
  if (latest is! Map && latest is! List) {
    if (source._numericValue(latest) case final value?) {
      yield (
        label: showSource ? source.name : null,
        value: value,
        unit: source.unit,
      );
    }
    return;
  }

  String displayPath(String path) =>
      showSource && multipleSources ? '${source.name} · $path' : path;

  Iterable<_PieValue> visit(Object? value, String path, String? unit) sync* {
    if (value is num && value.isFinite) {
      yield (label: displayPath(path), value: value, unit: unit);
    } else if (value is Map) {
      for (final MapEntry(key: key, value: child) in value.entries) {
        if (key is! String) continue;
        final childPath = path.isEmpty ? key : '$path.$key';
        final childUnit =
            source.unitOverride ?? source.source.fieldUnits[childPath] ?? unit;
        yield* visit(child, childPath, childUnit);
      }
    } else if (value is List) {
      for (final (index, child) in value.indexed) {
        if (child is! num || !child.isFinite) continue;
        yield (label: displayPath('$path[$index]'), value: child, unit: unit);
      }
    }
  }

  yield* visit(latest, '', source.unit);
}

class _PiePainter extends CustomPainter {
  const _PiePainter(this.slices);

  final List<({double part, Color color})> slices;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) / 2 - 7;
    if (radius <= 0) return;
    final width = radius * .42;
    final arc = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius - width / 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = slice.part * 2 * math.pi;
      paint.color = slice.color;
      canvas.drawArc(arc, start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_PiePainter old) => slices != old.slices;
}

class _StateChart extends StatelessWidget {
  const _StateChart({
    required this.series,
    required this.language,
    required this.start,
    required this.end,
    required this.intervals,
    required this.showSource,
  });

  final List<_PlotSeries> series;
  final String language;
  final DateTime? start;
  final DateTime? end;
  final bool intervals;
  final bool showSource;

  @override
  Widget build(BuildContext context) {
    final categories = {
      for (final source in series)
        for (final point in source.points)
          if (point.value != null) source.displayValue(point.value, language),
    }.toList()..sort();
    if (categories.isEmpty) {
      return _PlotMessage(
        localized(
          language,
          'Нет состояний за период',
          'No states in this range',
        ),
      );
    }
    final colors = {
      for (final (index, state) in categories.indexed)
        state: _seriesColors[index % _seriesColors.length],
    };
    final theme = Theme.of(context);
    final time = _timeRange(series, start, end);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomPaint(
            size: Size.infinite,
            painter: _StatePainter(
              series: series,
              language: language,
              time: time,
              colors: colors,
              fontFamily: theme.textTheme.bodySmall?.fontFamily,
              scaler: MediaQuery.textScalerOf(context),
              intervals: intervals,
              showSource: showSource,
            ),
          ),
        ),
        _PlotFooter(
          description: _timeZone(time),
          labels: [
            for (final entry in colors.entries)
              (name: entry.key, color: entry.value),
          ],
        ),
      ],
    );
  }
}

class _StatePainter extends CustomPainter {
  const _StatePainter({
    required this.series,
    required this.language,
    required this.time,
    required this.colors,
    required this.fontFamily,
    required this.scaler,
    required this.intervals,
    required this.showSource,
  });

  final List<_PlotSeries> series;
  final String language;
  final _Range time;
  final Map<String, Color> colors;
  final String? fontFamily;
  final TextScaler scaler;
  final bool intervals;
  final bool showSource;

  @override
  void paint(Canvas canvas, Size size) {
    final axisHeight = scaler.scale(_chartAxisSize) + 13;
    if (size.width < 36 || size.height < axisHeight + 10) return;
    var labelsWidth = 0.0;
    if (showSource) {
      for (final source in series) {
        final label = _chartText(source.name, fontFamily, scaler);
        labelsWidth = math.max(labelsWidth, label.width);
        label.dispose();
      }
    }
    final area = Rect.fromLTRB(
      math.min(size.width * .4, labelsWidth + 10),
      4,
      size.width - 8,
      size.height - axisHeight,
    );
    final rowHeight = area.height / series.length;
    final brush = Paint();
    final grid = Paint()..color = workspaceBorder.withValues(alpha: .7);
    _drawXAxis(
      canvas,
      size,
      area,
      range: time,
      label: (value) => _axisTime(value, time),
      fontFamily: fontFamily,
      scaler: scaler,
      calendar: true,
      grid: grid,
    );

    for (final (row, source) in series.indexed) {
      final y = area.top + rowHeight * row;
      if (showSource) {
        final name = _chartText(
          source.name,
          fontFamily,
          scaler,
          width: area.left - 6,
        );
        if (name.height <= rowHeight) {
          name.paint(canvas, Offset(0, y + (rowHeight - name.height) / 2));
        }
        name.dispose();
      }
      canvas.save();
      canvas.clipRect(area);
      for (final (index, point) in source.points.indexed) {
        final state = point.value;
        if (state == null) continue;
        final label = source.displayValue(state, language);
        brush.color = colors[label]!.withValues(alpha: .74);
        final left =
            area.left + area.width * time.fraction(_millis(point.time));
        final right = intervals && index + 1 < source.points.length
            ? area.left +
                  area.width *
                      time.fraction(_millis(source.points[index + 1].time))
            : left + 5;
        canvas.drawRect(
          Rect.fromLTRB(
            left,
            y + 1,
            math.max(left + 1, right),
            y + math.max(2, rowHeight - 1),
          ),
          brush,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StatePainter old) =>
      series != old.series ||
      colors != old.colors ||
      time != old.time ||
      language != old.language ||
      fontFamily != old.fontFamily ||
      scaler != old.scaler ||
      intervals != old.intervals ||
      showSource != old.showSource;
}
