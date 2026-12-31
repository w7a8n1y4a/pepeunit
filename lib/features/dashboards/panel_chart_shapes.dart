part of 'panel_visualization.dart';

typedef _PlotLayout = ({
  Rect rect,
  List<({double value, String label})> yTicks,
  double axisSize,
});

_PlotLayout _plotLayout(
  Size size,
  _ChartData data,
  String? fontFamily,
  TextScaler scaler,
  bool showXAxis,
  _AxisTextCache labels,
) {
  final axisSize = _axisSizeFor(size);
  final labelSize = scaler.scale(axisSize);
  final top = math.min(labelSize * .58, size.height * .25);
  final bottom = math.max(
    top + 1,
    size.height - (showXAxis ? math.min(labelSize + 8, size.height * .32) : 5),
  );
  final divisions = ((bottom - top) / (labelSize + 14)).floor().clamp(1, 6);
  final yValues = switch (data.mode) {
    _PlotMode.histogram => _countTicks(data.y.max.toInt(), divisions),
    _PlotMode.hourly => [
      for (var hour = 0; hour <= 24; hour += divisions > 4 ? 4 : 6)
        hour.toDouble(),
    ],
    _ => _valueTicks(data.y, divisions),
  };
  final yTicks = [
    for (final value in yValues) (value: value, label: data.yLabel(value)),
  ];
  var maximumWidth = 0.0;
  for (final tick in yTicks) {
    final text = labels.layout(
      tick.label,
      fontFamily,
      scaler,
      fontSize: axisSize,
    );
    maximumWidth = math.max(maximumWidth, text.width);
  }
  final left = math.min(maximumWidth + 8, size.width * .32);
  return (
    rect: Rect.fromLTRB(left, top, math.max(left + 1, size.width - 6), bottom),
    yTicks: yTicks,
    axisSize: axisSize,
  );
}

double _axisSizeFor(Size size) =>
    (math.min(size.width / 18, size.height / 9)).clamp(10.0, _chartAxisSize);

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.data,
    required this.layout,
    required this.fontFamily,
    required this.scaler,
    required this.showXAxis,
    required this.colors,
    required this.labels,
  });

  final _ChartData data;
  final _PlotLayout layout;
  final String? fontFamily;
  final TextScaler scaler;
  final bool showXAxis;
  final _PlotColors? colors;
  final _AxisTextCache labels;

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
        try {
          for (final series in data.series) {
            _drawLine(canvas, rect, series, shader);
          }
        } finally {
          shader?.dispose();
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
    for (final (value: value, label: label) in layout.yTicks) {
      final y = rect.bottom - rect.height * data.y.fraction(value);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
      final text = labels.layout(
        label,
        fontFamily,
        scaler,
        width: rect.left - 5,
        fontSize: layout.axisSize,
      );
      final labelTop = y - text.height / 2;
      if (labelTop + text.height + 3 <= lowerLabelEdge) {
        text.paint(
          canvas,
          Offset(math.max(0, rect.left - text.width - 5), labelTop),
        );
        lowerLabelEdge = labelTop;
      }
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
      axisSize: layout.axisSize,
      showLabels: showXAxis,
      grid: grid,
      labels: labels,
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
    _PlotPoint? last;
    Offset? segmentStart;
    var segmentLength = 0;
    var pendingHorizontal = false;

    void lineTo(_PlotPoint point) {
      final offset = _point(rect, point.x, point.y!);
      path.lineTo(offset.dx, offset.dy);
    }

    void finishSegment() {
      final point = last;
      if (point == null) return;
      if (segmentLength == 1) {
        canvas.drawCircle(segmentStart!, 3.4, dots);
      } else if (pendingHorizontal) {
        lineTo(point);
      }
      last = null;
      segmentLength = 0;
      pendingHorizontal = false;
    }

    for (final point in series.points) {
      final y = point.y;
      if (y == null) {
        finishSegment();
        continue;
      }
      final previous = last;
      if (previous == null) {
        final offset = _point(rect, point.x, y);
        segmentStart = offset;
        dots.color = _valueColor(y, series.color);
        path.moveTo(offset.dx, offset.dy);
      } else if (y == previous.y) {
        pendingHorizontal = true;
      } else {
        if (pendingHorizontal) lineTo(previous);
        lineTo(point);
        pendingHorizontal = false;
      }
      segmentLength++;
      last = point;
    }
    finishSegment();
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
    final tint = palette?.start ?? data.series.first.color;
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
    final first = data.series.first.color;
    final low = palette?.end == null
        ? (palette?.start ?? first).withValues(alpha: .24)
        : palette!.start;
    final high =
        palette?.end ??
        palette?.start ??
        panelSeriesColor(_seriesColors.indexOf(first) + 1);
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
      layout.axisSize != old.layout.axisSize ||
      showXAxis != old.showXAxis ||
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
  double axisSize = _chartAxisSize,
  bool showLabels = true,
  _AxisTextCache? labels,
}) {
  final spacing = scaler.scale(axisSize) * (calendar ? 6.4 : 4.8);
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
    if (!showLabels) continue;
    final caption = label(value);
    if (caption == previousLabel) continue;
    final text = (labels?.layout ?? _chartText)(
      caption,
      fontFamily,
      scaler,
      width: size.width,
      fontSize: axisSize,
    );
    final left = (x - text.width / 2).clamp(
      0,
      math.max(0, size.width - text.width),
    );
    if (left >= previousRight + 10) {
      text.paint(canvas, Offset(left.toDouble(), rect.bottom + 3));
      previousRight = left + text.width;
      previousLabel = caption;
    }
    if (labels == null) text.dispose();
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

class _AxisTextCache {
  static const _capacity = 32;
  final _texts = <(String, String?, TextScaler, double, double), TextPainter>{};

  TextPainter layout(
    String text,
    String? fontFamily,
    TextScaler scaler, {
    double width = double.infinity,
    double fontSize = _chartAxisSize,
  }) {
    final key = (text, fontFamily, scaler, width, fontSize);
    final result =
        _texts.remove(key) ??
        _chartText(text, fontFamily, scaler, width: width, fontSize: fontSize);
    _texts[key] = result;
    if (_texts.length > _capacity) _texts.remove(_texts.keys.first)!.dispose();
    return result;
  }

  void dispose() {
    for (final text in _texts.values) {
      text.dispose();
    }
    _texts.clear();
  }
}

TextPainter _chartText(
  String text,
  String? fontFamily,
  TextScaler scaler, {
  double width = double.infinity,
  Color color = workspaceSecondary,
  double fontSize = _chartAxisSize,
}) {
  return TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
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
    return LayoutBuilder(
      builder: (context, constraints) {
        const dividerHeight = 3.0;
        Widget gauge(int index, double height) {
          final (source: source, value: value) = values[index];
          return SizedBox(
            height: height,
            child: _gauge(source, value, Size(constraints.maxWidth, height)),
          );
        }

        if (values.length == 1) return gauge(0, constraints.maxHeight);
        final available =
            constraints.maxHeight - (values.length - 1) * dividerHeight;
        final itemHeight = circular
            ? (constraints.maxWidth / 2).clamp(64.0, 136.0)
            : math.max(38.0, available / values.length);
        return ListView.separated(
          primary: false,
          addRepaintBoundaries: false,
          padding: EdgeInsets.zero,
          itemCount: values.length,
          separatorBuilder: (context, index) =>
              const Divider(height: dividerHeight),
          itemBuilder: (context, index) => gauge(index, itemHeight),
        );
      },
    );
  }

  Widget _gauge(_PlotSeries source, double value, Size size) {
    final Size(:width, :height) = size;
    final bounds = source.bounds(minimum, maximum);
    final fraction = bounds.fraction(value).clamp(0.0, 1.0);
    final color = colors?.at(fraction) ?? source.color;
    final label = source.displayValue(value, language);
    final low = source.displayValue(bounds.min, language);
    final high = source.displayValue(bounds.max, language);
    final valueSize = circular
        ? (math.min(width, height) * .17).clamp(15.0, 38.0)
        : (height * .24).clamp(14.0, 23.0);
    final valueText = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: Colors.white, fontSize: valueSize),
    );
    final name = Text(
      source.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: workspaceSecondary,
        fontSize: _chartAxisSize,
      ),
    );
    final range = Row(
      children: [
        Expanded(child: Text(low, overflow: TextOverflow.ellipsis)),
        Expanded(
          child: Text(
            high,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Tooltip(
      message: [
        if (showSource) source.name,
        '$label   ($low – $high)',
      ].join('\n'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (circular) ...[
              if (showSource && height >= 56) Center(child: name),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: _GaugePainter(fraction, color)),
                    Align(
                      alignment: const Alignment(0, .52),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: valueText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              if (height >= 35 && showSource) name,
              Flexible(
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: math
                            .min(width * .065, height * .32)
                            .clamp(5.0, 38.0),
                        backgroundColor: workspaceBorder,
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    SizedBox(
                      width: math.min(width * .22, 96),
                      child: FittedBox(
                        alignment: AlignmentDirectional.centerEnd,
                        fit: BoxFit.scaleDown,
                        child: valueText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (height >= 114 && (circular || series.length == 1))
              DefaultTextStyle.merge(
                style: const TextStyle(
                  fontSize: _chartAxisSize,
                  color: workspaceSecondary,
                ),
                maxLines: 1,
                child: range,
              ),
          ],
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter(this.fraction, this.color);

  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width / 2, size.height) * .94 - 4;
    if (radius <= 0) return;
    final arc = Rect.fromCircle(
      center: Offset(size.width / 2, (size.height + radius) / 2 - 3),
      radius: radius,
    );
    final paint = Paint()
      ..color = workspaceBorder
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (radius * .14).clamp(4.0, 16.0);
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
    required this.paletteOffset,
    required this.fixedUnit,
  });

  final List<_PlotSeries> series;
  final String language;
  final bool showSource;
  final int paletteOffset;
  final bool fixedUnit;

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
          color: panelSeriesColor(paletteOffset + index),
        ),
    ];
    final chart = CustomPaint(
      painter: _PiePainter(slices),
      size: Size.infinite,
    );
    final labelText = [
      for (final (index, row) in values.indexed)
        [
          ?row.label,
          '${dashboardNumberLabel(row.value, unit: row.unit, language: language, fixedUnit: fixedUnit)} '
              '(${dashboardNumberLabel(slices[index].part * 100, language: language)}%)',
        ].join(' · '),
    ];
    final legend = ListView.builder(
      primary: false,
      addRepaintBoundaries: false,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      itemCount: values.length,
      itemBuilder: (context, index) {
        return Tooltip(
          message: labelText[index],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              labelText[index],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: slices[index].color,
                fontSize: _chartAxisSize,
              ),
            ),
          ),
        );
      },
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = layoutTextScalerOf(context);
        if (constraints.maxWidth >= scaler.scale(240) &&
            constraints.maxWidth / constraints.maxHeight >= 1.15) {
          return Row(
            children: [
              Expanded(flex: 3, child: chart),
              Expanded(flex: 2, child: legend),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: chart),
            if (constraints.maxHeight >= scaler.scale(58))
              _PlotFooter(
                labels: [
                  for (final (index, name) in labelText.indexed)
                    (name: name, color: slices[index].color),
                ],
              ),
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
    required this.showTime,
    required this.showSource,
    required this.paletteOffset,
  });

  final List<_PlotSeries> series;
  final String language;
  final DateTime? start;
  final DateTime? end;
  final bool intervals;
  final bool showTime;
  final bool showSource;
  final int paletteOffset;

  @override
  Widget build(BuildContext context) {
    final states = [for (final source in series) source.stateLabels(language)];
    final categories = {
      for (final row in states)
        for (final label in row) ?label,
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
        state: panelSeriesColor(paletteOffset + index),
    };
    final fillColors = {
      for (final MapEntry(key: label, value: color) in colors.entries)
        label: color.withValues(alpha: .74),
    };
    final fills = [
      for (final row in states) [for (final label in row) fillColors[label]],
    ];
    final theme = Theme.of(context);
    final time = _timeRange(series, start, end);
    final scaler = MediaQuery.textScalerOf(context);
    final chart = CustomPaint(
      size: Size.infinite,
      painter: _StatePainter(
        series: series,
        time: time,
        fills: fills,
        fontFamily: theme.textTheme.bodySmall?.fontFamily,
        scaler: scaler,
        intervals: intervals,
        showTime: showTime,
        showSource: showSource,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: chart),
          if (constraints.maxHeight >= scaler.scale(64))
            _PlotFooter(
              labels: [
                for (final entry in colors.entries)
                  (name: entry.key, color: entry.value),
              ],
            ),
        ],
      ),
    );
  }
}

class _StatePainter extends CustomPainter {
  const _StatePainter({
    required this.series,
    required this.time,
    required this.fills,
    required this.fontFamily,
    required this.scaler,
    required this.intervals,
    required this.showTime,
    required this.showSource,
  });

  final List<_PlotSeries> series;
  final _Range time;
  final List<List<Color?>> fills;
  final String? fontFamily;
  final TextScaler scaler;
  final bool intervals;
  final bool showTime;
  final bool showSource;

  @override
  void paint(Canvas canvas, Size size) {
    final fontSize = _axisSizeFor(size);
    final axisHeight = showTime ? scaler.scale(fontSize) + 7 : 4;
    if (size.width < 36 || size.height < axisHeight + 10) return;
    var labelsWidth = 0.0;
    if (showSource) {
      for (final source in series) {
        final label = _chartText(
          source.name,
          fontFamily,
          scaler,
          fontSize: fontSize,
        );
        labelsWidth = math.max(labelsWidth, label.width);
        label.dispose();
      }
    }
    final area = Rect.fromLTRB(
      math.min(size.width * .28, labelsWidth + 7),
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
      axisSize: fontSize,
      showLabels: showTime,
    );

    for (final (row, source) in series.indexed) {
      final y = area.top + rowHeight * row;
      if (showSource) {
        final name = _chartText(
          source.name,
          fontFamily,
          scaler,
          width: area.left - 6,
          fontSize: fontSize,
        );
        if (name.height <= rowHeight) {
          name.paint(canvas, Offset(0, y + (rowHeight - name.height) / 2));
        }
        name.dispose();
      }
      canvas.save();
      canvas.clipRect(area);
      for (final (index, point) in source.points.indexed) {
        final color = fills[row][index];
        if (color == null) continue;
        brush.color = color;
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
      fills != old.fills ||
      time != old.time ||
      fontFamily != old.fontFamily ||
      scaler != old.scaler ||
      intervals != old.intervals ||
      showTime != old.showTime ||
      showSource != old.showSource;
}
