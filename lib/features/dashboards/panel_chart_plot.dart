part of 'panel_visualization.dart';

enum _PlotMode { line, bars, histogram, heat, hourly, candles, scatter }

typedef _PlotPoint = ({double x, double? y});

class _ChartSeries {
  _ChartSeries(this.source, this.points, {this.item, this.colorOverride});

  final _PlotSeries source;
  final List<_PlotPoint> points;
  final int? item;
  final Color? colorOverride;

  String? label({required bool showSource}) {
    final index = item;
    if (index == null) return showSource ? source.name : null;
    return showSource ? '${source.name} [$index]' : '[$index]';
  }

  Color get color => colorOverride ?? source.color;

  late final statistics = _statistics();
  late final median = _median();

  double? _median() {
    final values = [for (final point in points) ?point.y]..sort();
    if (values.isEmpty) return null;
    final middle = values.length ~/ 2;
    return values.length.isOdd
        ? values[middle]
        : (values[middle - 1] + values[middle]) / 2;
  }

  ({double min, double last, double max})? _statistics() {
    double? last;
    var lower = double.infinity;
    var upper = double.negativeInfinity;
    for (final point in points) {
      final value = point.y;
      if (value == null) continue;
      last = value;
      lower = math.min(lower, value);
      upper = math.max(upper, value);
    }
    return last == null ? null : (min: lower, last: last, max: upper);
  }
}

class _Range {
  const _Range(this.min, this.max);

  factory _Range.enclosing(
    Iterable<double> values, {
    double? minimum,
    double? maximum,
    bool includeZero = false,
    bool pad = false,
  }) {
    var lower = includeZero ? 0.0 : double.infinity;
    var upper = includeZero ? 0.0 : double.negativeInfinity;
    for (final value in values) {
      if (!value.isFinite) continue;
      lower = math.min(lower, value);
      upper = math.max(upper, value);
    }
    if (!lower.isFinite) lower = 0;
    if (!upper.isFinite) upper = 1;
    final span = upper - lower;
    if (pad && span > 0 && span.isFinite) {
      final margin = span * .07;
      final paddedLower = lower - margin;
      final paddedUpper = upper + margin;
      if ((!includeZero || lower != 0) && paddedLower.isFinite) {
        lower = paddedLower;
      }
      if ((!includeZero || upper != 0) && paddedUpper.isFinite) {
        upper = paddedUpper;
      }
    }
    final min = minimum ?? lower;
    final max = maximum ?? upper;
    if (min < max) return _Range(min, max);
    final anchor = minimum ?? maximum ?? min;
    final delta = anchor == 0
        ? 1.0
        : math.max(anchor.abs() * .05, double.minPositive);
    final left = anchor - delta;
    final right = anchor + delta;
    if (maximum != null || !right.isFinite) return _Range(left, anchor);
    if (minimum != null || !left.isFinite) return _Range(anchor, right);
    if (includeZero && anchor == 0) return const _Range(0, 1);
    return _Range(left, right);
  }

  final double min;
  final double max;

  double get width => max - min;

  bool contains(double value) => value >= min && value <= max;
  double fraction(double value) => width.isFinite
      ? (value - min) / width
      : (value / 2 - min / 2) / (max / 2 - min / 2);
  double at(double fraction) => width.isFinite
      ? min + width * fraction
      : min * (1 - fraction) + max * fraction;

  int bin(double value, int bins) {
    return (fraction(value).clamp(0, 1) * bins).floor().clamp(0, bins - 1);
  }
}

class _ChartData {
  const _ChartData({
    required this.mode,
    required this.series,
    required this.x,
    required this.y,
    required this.xLabel,
    required this.yLabel,
    required this.description,
    this.bins = 0,
    this.xCalendar = false,
    this.colorRange,
    this.colorLabel,
  });

  final _PlotMode mode;
  final List<_ChartSeries> series;
  final _Range x;
  final _Range y;
  final String Function(double) xLabel;
  final String Function(double) yLabel;
  final String description;
  final int bins;
  final bool xCalendar;
  final _Range? colorRange;
  final String Function(double)? colorLabel;

  bool get showsLegend => mode != _PlotMode.heat && mode != _PlotMode.hourly;

  String tooltipX(double value) {
    if (xCalendar) {
      return _timestampLabel(
        DateTime.fromMillisecondsSinceEpoch(value.round(), isUtc: true),
      );
    }
    if (mode == _PlotMode.histogram) {
      final index = x.bin(value, bins);
      return '${xLabel(x.at(index / bins))}–${xLabel(x.at((index + 1) / bins))}';
    }
    return xLabel(value);
  }
}

class _NumericChart extends StatefulWidget {
  const _NumericChart({
    required this.type,
    required this.series,
    required this.language,
    required this.minimum,
    required this.maximum,
    required this.start,
    required this.end,
    required this.showTime,
    required this.showSource,
    required this.showLegend,
    required this.colors,
    this.xUnit,
    this.yUnit,
    required this.paletteOffset,
    required this.statisticsTable,
    super.key,
  });

  final String type;
  final List<_PlotSeries> series;
  final String language;
  final double? minimum;
  final double? maximum;
  final DateTime? start;
  final DateTime? end;
  final bool showTime;
  final bool showSource;
  final bool showLegend;
  final _PlotColors? colors;
  final String? xUnit;
  final String? yUnit;
  final int paletteOffset;
  final bool statisticsTable;

  @override
  State<_NumericChart> createState() => _NumericChartState();
}

class _NumericChartState extends State<_NumericChart> {
  String? _selectedUnit;
  Object? _dataKey;
  _ChartData? _chartData;

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    final xy = widget.type == 'xychart';
    final numeric = [
      for (final source in widget.series)
        if (xy || source.hasNumbers) source,
    ];
    if (numeric.isEmpty) {
      return _PlotMessage(
        localized(
          language,
          'Выберите числовой источник',
          'Choose a numeric source',
        ),
      );
    }

    final units = numeric.map((source) => source.unit ?? '').toSet();
    final currentUnit = units.contains(_selectedUnit)
        ? _selectedUnit!
        : units.first;
    final dataKey = (
      widget.series,
      widget.type,
      language,
      widget.start,
      widget.end,
      widget.minimum,
      widget.maximum,
      widget.showSource,
      widget.colors?.end != null,
      widget.xUnit,
      widget.yUnit,
      currentUnit,
    );
    if (_dataKey != dataKey) {
      _dataKey = dataKey;
      final applicable = xy
          ? numeric
          : numeric
                .where((source) => (source.unit ?? '') == currentUnit)
                .toList();
      _chartData = _data(applicable, currentUnit);
    }
    final data = _chartData;
    if (data == null) {
      return _PlotMessage(
        xy
            ? localized(
                language,
                'Нужны значения x и y либо два ряда с общим временем',
                'Provide x and y values or two series with matching timestamps',
              )
            : localized(language, 'Нет числовых значений', 'No numeric values'),
      );
    }
    final colors = widget.colors;
    final legendColor = colors?.at(.5);
    final labels = [
      if (widget.showLegend && data.showsLegend)
        for (final source in data.series)
          if (source.label(showSource: widget.showSource) case final label?)
            (name: label, color: legendColor ?? source.color, series: source),
    ];
    final scale = colors?.end == null ? null : _colorScale(colors!, data);
    final plot = Semantics(
      label: data.description.isEmpty ? null : data.description,
      child: _PlotArea(
        data: data,
        showTime: widget.showTime,
        showSource: widget.showSource,
        colors: colors,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!xy && units.length > 1)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: currentUnit,
                isDense: true,
                style: const TextStyle(fontSize: _chartLabelSize),
                items: [
                  for (final unit in units)
                    DropdownMenuItem(
                      value: unit,
                      child: Text(
                        unit.isEmpty
                            ? localized(language, 'Без единицы', 'No unit')
                            : dashboardUnitLabel(unit, language: language),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _selectedUnit = value),
              ),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scaler = MediaQuery.textScalerOf(context);
              final table = widget.statisticsTable && labels.isNotEmpty;
              final side =
                  data.mode == _PlotMode.line &&
                  widget.showSource &&
                  labels.isNotEmpty &&
                  constraints.maxWidth >= scaler.scale(table ? 610 : 470) &&
                  constraints.maxHeight >= scaler.scale(88);
              if (side) {
                final width = (constraints.maxWidth * (table ? .44 : .31))
                    .clamp(
                      scaler.scale(table ? 282 : 142),
                      scaler.scale(table ? 480 : 244),
                    );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: plot),
                    const VerticalDivider(width: 14),
                    SizedBox(
                      width: width,
                      child: _PlotStatistics(
                        labels: labels,
                        language: language,
                        showMedian: table,
                      ),
                    ),
                  ],
                );
              }
              if (table && constraints.maxHeight >= scaler.scale(170)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: plot),
                    const Divider(height: 16),
                    SizedBox(
                      height: constraints.maxHeight * .36,
                      child: _PlotStatistics(
                        labels: labels,
                        language: language,
                        showMedian: true,
                      ),
                    ),
                  ],
                );
              }
              if (labels.isEmpty && scale == null) return plot;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: plot),
                  if (constraints.maxHeight >= scaler.scale(68))
                    _PlotFooter(
                      labels: [
                        for (final row in labels)
                          (name: row.name, color: row.color),
                      ],
                      scale: scale,
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _colorScale(_PlotColors colors, _ChartData data) {
    final language = widget.language;
    final range = data.colorRange ?? data.y;
    final label = data.colorLabel ?? data.yLabel;
    final density = data.mode == _PlotMode.heat;
    const style = TextStyle(
      fontSize: _chartAxisSize,
      color: workspaceSecondary,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Text(
          density ? localized(language, 'Меньше', 'Fewer') : label(range.min),
          style: style,
        ),
        Container(
          width: 48,
          height: 7,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [colors.start, colors.end!]),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Text(
          density ? localized(language, 'Больше', 'More') : label(range.max),
          style: style,
        ),
      ],
    );
  }

  _ChartData? _data(List<_PlotSeries> sources, String unit) {
    final language = widget.language;
    final mode = switch (widget.type) {
      'barchart' => _PlotMode.bars,
      'histogram' => _PlotMode.histogram,
      'heatmap' => _PlotMode.heat,
      'hourly-heatmap' => _PlotMode.hourly,
      'candlestick' => _PlotMode.candles,
      'xychart' => _PlotMode.scatter,
      _ => _PlotMode.line,
    };
    final trend = widget.type == 'trend';
    if (mode == _PlotMode.scatter) return _scatterData(sources, unit);
    final (series, arraysClipped) = _numericSeries(
      sources,
      mode,
      trend: trend,
      paletteOffset: widget.paletteOffset,
    );
    if (series.isEmpty) return null;
    final time = _timeRange(sources, widget.start, widget.end);
    final x = switch (mode) {
      _PlotMode.hourly => _localDays(time),
      _ when trend => _Range.enclosing(
        sources.map((source) => (source.points.length - 1).toDouble()),
        includeZero: true,
      ),
      _ => time,
    };
    final ranges = _Range.enclosing(
      series.expand(
        (channel) => channel.points
            .where((point) {
              return mode == _PlotMode.histogram ||
                  trend ||
                  time.contains(point.x);
            })
            .map((point) => point.y)
            .whereType<double>(),
      ),
      minimum: widget.minimum,
      maximum: widget.maximum,
      includeZero: mode == _PlotMode.bars,
      pad: mode != _PlotMode.histogram,
    );
    if (mode == _PlotMode.histogram) {
      return _histogram(
        series,
        ranges,
        language,
        unit,
        fixedUnit: widget.xUnit != null,
      );
    }
    String timeLabel(double value) =>
        _axisTime(value, x, dayOnly: mode == _PlotMode.hourly);
    String valueLabel(double value) => _axisValue(
      value,
      unit,
      language,
      ranges,
      fixedUnit: widget.xUnit != null,
    );
    final description = switch (mode) {
      _PlotMode.bars => localized(
        language,
        'Среднее по интервалу',
        'Mean per interval',
      ),
      _PlotMode.candles => localized(
        language,
        'Первое, минимум, максимум и последнее за интервал',
        'First, low, high, and last per interval',
      ),
      _PlotMode.heat => localized(language, 'Число отсчётов', 'Sample density'),
      _PlotMode.hourly => [
        localized(language, 'Среднее по часу', 'Hourly mean'),
        if (widget.colors?.end == null)
          '${valueLabel(ranges.min)}–${valueLabel(ranges.max)}',
      ].join(' · '),
      _ when trend => localized(language, 'Порядок отсчётов', 'Sample order'),
      _ => '',
    };
    final y = mode == _PlotMode.hourly ? const _Range(0, 24) : ranges;
    return _ChartData(
      mode: mode,
      series: series,
      x: x,
      y: y,
      xLabel: trend ? (value) => value.round().toString() : timeLabel,
      yLabel: mode == _PlotMode.hourly
          ? (value) => '${_pad(value.toInt())}:00'
          : valueLabel,
      description: [
        if (description.isNotEmpty) description,
        if (arraysClipped)
          localized(
            language,
            'Первые $_arrayLineLimit элементов массива',
            'First $_arrayLineLimit array elements',
          ),
      ].join(' · '),
      xCalendar: !trend,
      colorRange: mode == _PlotMode.hourly ? ranges : null,
      colorLabel: mode == _PlotMode.hourly ? valueLabel : null,
    );
  }

  _ChartData? _scatterData(List<_PlotSeries> sources, String unit) {
    final language = widget.language;
    final pairs = <_ChartSeries>[];
    for (final source in sources) {
      final points = <_PlotPoint>[];
      for (final point in source.points) {
        final value = point.value;
        if (value is! Map) continue;
        final x = source.number(value['x']);
        final y = source.number(value['y']);
        if (x != null && y != null) points.add((x: x, y: y));
      }
      if (points.isNotEmpty) pairs.add(_ChartSeries(source, points));
    }
    String? xName;
    String? yName;
    if (pairs.isEmpty && sources.length == 2) {
      final [a, b] = sources;
      final xRows = {
        for (final point in a.points) point.time: a.number(point.value),
      };
      final points = <_PlotPoint>[];
      for (final point in b.points) {
        final x = xRows[point.time];
        final y = b.number(point.value);
        if (x != null && y != null) points.add((x: x, y: y));
      }
      if (points.isNotEmpty) {
        pairs.add(_ChartSeries(b, points));
        xName = a.name;
        yName = b.name;
      }
    }
    if (pairs.isEmpty) return null;
    final x = _Range.enclosing(
      pairs.expand((series) => series.points.map((point) => point.x)),
      pad: true,
    );
    final y = _Range.enclosing(
      pairs.expand((series) => series.points.map((point) => point.y!)),
      minimum: widget.minimum,
      maximum: widget.maximum,
      pad: true,
    );
    final xUnit =
        widget.xUnit ?? (xName == null ? '' : sources.first.unit ?? '');
    final yUnit =
        widget.yUnit ?? (yName == null ? unit : sources.last.unit ?? '');
    return _ChartData(
      mode: _PlotMode.scatter,
      series: pairs,
      x: x,
      y: y,
      xLabel: (value) => _axisValue(
        value,
        xUnit,
        language,
        x,
        fixedUnit: widget.xUnit != null,
      ),
      yLabel: (value) => _axisValue(
        value,
        yUnit,
        language,
        y,
        fixedUnit: widget.yUnit != null,
      ),
      description: xName != null && widget.showSource
          ? 'X · $xName    Y · $yName'
          : '',
    );
  }
}

const _arrayLineLimit = 16;

(List<_ChartSeries>, bool) _numericSeries(
  List<_PlotSeries> sources,
  _PlotMode mode, {
  required bool trend,
  required int paletteOffset,
}) {
  final channels = <_ChartSeries>[];
  var arraysClipped = false;
  var colorIndex = paletteOffset;
  for (final source in sources) {
    final length = mode == _PlotMode.line
        ? source.points.fold(0, (length, point) {
            final value = point.value;
            return value is List ? math.max(length, value.length) : length;
          })
        : 0;
    final color = panelSeriesColor(colorIndex);
    if (mode == _PlotMode.line && length > 0) {
      arraysClipped |= length > _arrayLineLimit;
      for (var item = 0; item < math.min(length, _arrayLineLimit); item++) {
        final points = [
          for (final (index, point) in source.points.indexed)
            (
              x: trend ? index.toDouble() : _millis(point.time),
              y: _lineValue(source, point, item),
            ),
        ];
        if (points.any((point) => point.y != null)) {
          channels.add(
            _ChartSeries(
              source,
              points,
              item: item,
              colorOverride: panelSeriesColor(colorIndex),
            ),
          );
          colorIndex++;
        }
      }
      continue;
    }

    final points = <_PlotPoint>[];
    for (final (index, point) in source.points.indexed) {
      final x = trend ? index.toDouble() : _millis(point.time);
      final value = point.value;
      if (value is List) {
        for (final item in value.whereType<num>()) {
          if (item.isFinite) points.add((x: x, y: item.toDouble()));
        }
      } else {
        points.add((x: x, y: source.number(value)));
      }
    }
    if (points.any((point) => point.y != null)) {
      channels.add(_ChartSeries(source, points, colorOverride: color));
      colorIndex++;
    }
  }
  return (channels, arraysClipped);
}

double? _lineValue(_PlotSeries source, DashboardPoint point, int item) {
  final value = point.value;
  if (value is! List) return item == 0 ? source.number(value) : null;
  if (item >= value.length) return null;
  final entry = value[item];
  return entry is num && entry.isFinite ? entry.toDouble() : null;
}

_ChartData _histogram(
  List<_ChartSeries> input,
  _Range range,
  String language,
  String unit, {
  required bool fixedUnit,
}) {
  final samples = input.fold<int>(
    0,
    (total, series) =>
        total + series.points.where((point) => point.y != null).length,
  );
  final bins = math
      .sqrt(samples)
      .ceil()
      .clamp(math.min(samples, 4), 24)
      .toInt();
  var maximum = 0;
  final groups = <_ChartSeries>[];
  for (final series in input) {
    final counts = List<int>.filled(bins, 0);
    for (final point in series.points) {
      final y = point.y;
      if (y != null && range.contains(y)) counts[range.bin(y, bins)]++;
    }
    for (final count in counts) {
      maximum = math.max(maximum, count);
    }
    groups.add(
      _ChartSeries(series.source, [
        for (var index = 0; index < bins; index++)
          (x: range.at((index + 0.5) / bins), y: counts[index].toDouble()),
      ], colorOverride: series.color),
    );
  }
  final counts = _Range(0, math.max(1, maximum).toDouble());
  return _ChartData(
    mode: _PlotMode.histogram,
    series: groups,
    x: range,
    y: counts,
    xLabel: (value) =>
        _axisValue(value, unit, language, range, fixedUnit: fixedUnit),
    yLabel: (value) => _axisValue(value, '', language, counts),
    description: localized(language, 'Число отсчётов', 'Sample count'),
    bins: bins,
  );
}

double _millis(DateTime value) => value.millisecondsSinceEpoch.toDouble();

_Range _timeRange(List<_PlotSeries> series, DateTime? start, DateTime? end) {
  final earliest = series
      .map((source) => _millis(source.points.first.time))
      .reduce(math.min);
  final latest = series
      .map((source) => _millis(source.points.last.time))
      .reduce(math.max);
  final from = start == null ? earliest : _millis(start);
  final until = end == null ? latest : _millis(end);
  if (until > from && latest >= from && earliest <= until) {
    return _Range(from, until);
  }
  if (latest > earliest) return _Range(earliest, latest);
  return _Range(earliest - 1000, earliest + 1000);
}

DateTime _localAt(double milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds.round());

_Range _localDays(_Range range) {
  final start = _localAt(range.min);
  final end = _localAt(range.max - 1);
  return _Range(
    _millis(DateTime(start.year, start.month, start.day)),
    _millis(DateTime(end.year, end.month, end.day + 1)),
  );
}

const _second = Duration.millisecondsPerSecond;
const _minute = Duration.millisecondsPerMinute;
const _hour = Duration.millisecondsPerHour;
const _day = Duration.millisecondsPerDay;
const _timeSteps = [
  1,
  2,
  5,
  10,
  20,
  50,
  100,
  200,
  500,
  _second,
  2 * _second,
  5 * _second,
  10 * _second,
  15 * _second,
  30 * _second,
  _minute,
  2 * _minute,
  5 * _minute,
  10 * _minute,
  15 * _minute,
  30 * _minute,
  _hour,
  2 * _hour,
  3 * _hour,
  6 * _hour,
  12 * _hour,
  _day,
  2 * _day,
  3 * _day,
  7 * _day,
  14 * _day,
  30 * _day,
];

List<double> _timeTicks(_Range range, int divisions, {bool dayOnly = false}) {
  final desired = math.max(dayOnly ? _day : 1, range.width / divisions);
  final step = _timeSteps.firstWhere(
    (step) => step >= desired,
    orElse: () => (desired / _day).ceil() * _day,
  );
  final start = _localAt(range.min);
  final ticks = <double>[];
  if (step >= _day) {
    var tick = DateTime(start.year, start.month, start.day);
    while (_millis(tick) <= range.max) {
      final value = _millis(tick);
      if (value >= range.min) ticks.add(value);
      tick = DateTime(tick.year, tick.month, tick.day + step ~/ _day);
    }
  } else {
    final offset = start.timeZoneOffset.inMilliseconds;
    final first = (((range.min + offset) / step).ceil() * step - offset)
        .toDouble();
    for (var tick = first; tick <= range.max; tick += step) {
      ticks.add(tick);
    }
  }
  return ticks.isEmpty ? [range.min] : ticks;
}

String _axisTime(double value, _Range range, {bool dayOnly = false}) {
  final time = _localAt(value);
  final start = _localAt(range.min);
  final end = _localAt(range.max);
  final crossesDate =
      start.year != end.year ||
      start.month != end.month ||
      start.day != end.day;
  final date = '${_pad(time.day)}.${_pad(time.month)}';
  if (dayOnly || range.width >= 4 * _day) {
    return start.year != end.year ? '$date.${time.year}' : date;
  }
  final clock = '${_pad(time.hour)}:${_pad(time.minute)}';
  final detailed = switch (range.width) {
    < 3000 =>
      '$clock:${_pad(time.second)}.${time.millisecond.toString().padLeft(3, '0')}',
    <= 5 * _minute => '$clock:${_pad(time.second)}',
    _ => clock,
  };
  return crossesDate ? '$date $detailed' : detailed;
}

String _axisValue(
  double value,
  String unit,
  String language,
  _Range range, {
  bool fixedUnit = false,
}) => dashboardNumberLabel(
  value,
  language: language,
  unit: unit,
  step: range.width / 10,
  fixedUnit: fixedUnit,
);

class _PlotFooter extends StatelessWidget {
  const _PlotFooter({required this.labels, this.scale});

  final List<({String name, Color color})> labels;
  final Widget? scale;

  @override
  Widget build(BuildContext context) {
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(_chartAxisSize) * 1.3;
    return SizedBox(
      height: labelHeight + 3,
      child: ListView(
        addRepaintBoundaries: false,
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        scrollDirection: Axis.horizontal,
        children: [
          if (scale case final gradient?)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: gradient,
            ),
          for (final source in labels)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Text(
                source.name,
                style: TextStyle(fontSize: _chartAxisSize, color: source.color),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _StatisticsLabel = ({String name, Color color, _ChartSeries series});

enum _StatisticsColumn {
  series('Ряд', 'Series'),
  median('Мед.', 'Median'),
  last('Посл.', 'Last'),
  max('Макс.', 'Max'),
  min('Мин.', 'Min');

  const _StatisticsColumn(this.ru, this.en);

  final String ru;
  final String en;

  double? value(_ChartSeries series) => switch (this) {
    _StatisticsColumn.series => null,
    _StatisticsColumn.median => series.median,
    _StatisticsColumn.last => series.statistics?.last,
    _StatisticsColumn.max => series.statistics?.max,
    _StatisticsColumn.min => series.statistics?.min,
  };
}

class _PlotStatistics extends StatefulWidget {
  const _PlotStatistics({
    required this.labels,
    required this.language,
    this.showMedian = false,
  });

  final List<_StatisticsLabel> labels;
  final String language;
  final bool showMedian;

  @override
  State<_PlotStatistics> createState() => _PlotStatisticsState();
}

class _PlotStatisticsState extends State<_PlotStatistics> {
  final _tableScroll = ScrollController();
  _StatisticsColumn? _sortColumn;
  var _ascending = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stored = PageStorage.maybeOf(context)?.readState(context);
    if (stored case (final _StatisticsColumn column, final bool ascending)) {
      _sortColumn = column;
      _ascending = ascending;
    }
  }

  @override
  void dispose() {
    _tableScroll.dispose();
    super.dispose();
  }

  void _sortBy(_StatisticsColumn column) {
    setState(() {
      _ascending = _sortColumn == column
          ? !_ascending
          : column == _StatisticsColumn.series;
      _sortColumn = column;
    });
    PageStorage.maybeOf(context)?.writeState(context, (column, _ascending));
    if (_tableScroll.hasClients) _tableScroll.jumpTo(0);
  }

  String get language => widget.language;

  @override
  Widget build(BuildContext context) =>
      widget.showMedian ? _table() : _legend();

  List<_StatisticsLabel> _tableLabels() {
    final column = _sortColumn;
    if (column == null) return widget.labels;
    final rows = widget.labels.indexed.toList();
    rows.sort((left, right) {
      final comparison = _compare(column, left.$2, right.$2);
      return comparison == 0 ? left.$1.compareTo(right.$1) : comparison;
    });
    return [for (final (_, label) in rows) label];
  }

  int _compare(
    _StatisticsColumn column,
    _StatisticsLabel left,
    _StatisticsLabel right,
  ) {
    final names = left.name.toLowerCase().compareTo(right.name.toLowerCase());
    if (column == _StatisticsColumn.series) return _ascending ? names : -names;
    final a = column.value(left.series);
    final b = column.value(right.series);
    if (a == null) return b == null ? names : 1;
    if (b == null) return -1;
    final values = a.compareTo(b);
    if (values == 0) return names;
    return _ascending ? values : -values;
  }

  Widget _table() {
    final labels = _tableLabels();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 4,
          children: [
            for (final column in _StatisticsColumn.values)
              Expanded(
                flex: column == _StatisticsColumn.series ? 3 : 1,
                child: _heading(column),
              ),
          ],
        ),
        const Divider(height: 12),
        Expanded(
          child: ListView.separated(
            key: const PageStorageKey('statistics-scroll'),
            controller: _tableScroll,
            primary: false,
            padding: EdgeInsets.zero,
            itemCount: labels.length,
            separatorBuilder: (_, index) => const Divider(height: 10),
            itemBuilder: (context, index) {
              final label = labels[index];
              final stats = label.series.statistics;
              if (stats == null) return const SizedBox.shrink();
              final source = label.series.source;
              return _tableRow(label.name, label.color, [
                for (final value in [
                  label.series.median!,
                  stats.last,
                  stats.max,
                  stats.min,
                ])
                  if (source.unit == 's')
                    dashboardNumberLabel(
                      value * 1000,
                      language: language,
                      unit: 'ms',
                      fixedUnit: true,
                    )
                  else
                    source.displayValue(value, language),
              ]);
            },
          ),
        ),
      ],
    );
  }

  Widget _heading(_StatisticsColumn column) {
    final label = localized(language, column.ru, column.en);
    final active = _sortColumn == column;
    final direction = _ascending
        ? localized(language, 'По возрастанию', 'Ascending')
        : localized(language, 'По убыванию', 'Descending');
    final hint = active
        ? '$label · $direction'
        : localized(language, 'Сортировать по «$label»', 'Sort by $label');
    return Tooltip(
      message: hint,
      child: InkWell(
        onTap: () => _sortBy(column),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Align(
            alignment: column == _StatisticsColumn.series
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: workspaceSecondary,
                      fontSize: _chartAxisSize,
                    ),
                  ),
                  Icon(
                    active
                        ? (_ascending
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down)
                        : Icons.unfold_more,
                    size: 12,
                    color: workspaceSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tableRow(String name, Color color, List<String> values) => Row(
    spacing: 4,
    children: [
      Expanded(flex: 3, child: _tableText(name, color)),
      for (final value in values)
        Expanded(child: _tableText(value, Colors.white, trailing: true)),
    ],
  );

  Widget _tableText(String value, Color color, {bool trailing = false}) {
    final label = Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontSize: _chartAxisSize),
    );
    return Tooltip(
      message: value,
      child: trailing
          ? Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FittedBox(fit: BoxFit.scaleDown, child: label),
            )
          : label,
    );
  }

  Widget _legend() => ListView.builder(
    primary: false,
    addRepaintBoundaries: false,
    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
    itemCount: widget.labels.length + 1,
    itemBuilder: (context, index) {
      if (index == 0) {
        return _row([
          localized(language, 'Мин.', 'Min'),
          localized(language, 'Посл.', 'Last'),
          localized(language, 'Макс.', 'Max'),
        ], workspaceSecondary);
      }
      final label = widget.labels[index - 1];
      final stats = label.series.statistics;
      if (stats == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 5, bottom: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: label.name,
              child: Text(
                label.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: label.color, fontSize: _chartAxisSize),
              ),
            ),
            _row([
              for (final value in [stats.min, stats.last, stats.max])
                label.series.source.displayValue(value, language),
            ], Colors.white),
          ],
        ),
      );
    },
  );

  Widget _row(List<String> values, Color color) => Row(
    spacing: 4,
    children: [
      for (final value in values)
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: _chartAxisSize),
          ),
        ),
    ],
  );
}

class _PlotArea extends StatefulWidget {
  const _PlotArea({
    required this.data,
    required this.showTime,
    required this.showSource,
    required this.colors,
  });

  final _ChartData data;
  final bool showTime;
  final bool showSource;
  final _PlotColors? colors;

  @override
  State<_PlotArea> createState() => _PlotAreaState();
}

class _PlotAreaState extends State<_PlotArea> {
  final _labels = _AxisTextCache();
  Offset? _pointer;
  _PlotSelection? _selection;
  (_ChartData, Size, String?, TextScaler, bool)? _lastLayout;
  _PlotLayout? _layout;
  Object? _plotKey;
  Widget? _plot;

  @override
  void dispose() {
    _labels.dispose();
    super.dispose();
  }

  void _track(Offset? position) {
    if (position == _pointer) return;
    _pointer = position;
    final area = _layout?.rect;
    final selection = area == null ? null : _selectionIn(area);
    if (selection != _selection) setState(() => _selection = selection);
  }

  _PlotSelection? _selectionIn(Rect area) {
    final pointer = _pointer;
    if (pointer == null || !area.contains(pointer)) return null;
    return _selectPoint(widget.data, area, pointer);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final theme = Theme.of(context);
    final fontFamily = theme.textTheme.bodySmall?.fontFamily;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final showXAxis = !data.xCalendar || widget.showTime;
        final layoutKey = (data, size, fontFamily, scaler, showXAxis);
        if (_lastLayout != layoutKey) {
          _lastLayout = layoutKey;
          _layout = _plotLayout(
            size,
            data,
            fontFamily,
            scaler,
            showXAxis,
            _labels,
          );
          _selection = _selectionIn(_layout!.rect);
        }
        final layout = _layout!;
        final plotKey = (layoutKey, widget.colors, widget.showSource);
        if (_plotKey != plotKey) {
          _plotKey = plotKey;
          final seriesLabel = data.series
              .map((series) => series.label(showSource: widget.showSource))
              .whereType<String>()
              .join(', ');
          _plot = Semantics(
            label: seriesLabel.isEmpty ? null : seriesLabel,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _ChartPainter(
                  data: data,
                  layout: layout,
                  fontFamily: fontFamily,
                  scaler: scaler,
                  showXAxis: showXAxis,
                  colors: widget.colors,
                  labels: _labels,
                ),
                size: Size.infinite,
              ),
            ),
          );
        }
        final area = layout.rect;
        final selection = _selection;
        final tooltip = selection == null
            ? null
            : [
                ?selection.source.label(showSource: widget.showSource),
                [
                  if (!data.xCalendar || widget.showTime)
                    data.tooltipX(selection.point.x),
                  data.yLabel(selection.point.y!),
                ].join(' · '),
              ].join('\n');
        return MouseRegion(
          onHover: (event) => _track(event.localPosition),
          onExit: (_) => _track(null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => _track(details.localPosition),
            onTapCancel: () => _track(null),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _plot!,
                if (selection != null)
                  Positioned(
                    left: selection.offset.dx,
                    top: area.top,
                    bottom: size.height - area.bottom,
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: workspaceSecondary.withValues(alpha: .64),
                        child: const SizedBox(width: 1),
                      ),
                    ),
                  ),
                if (tooltip != null)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: _PlotTooltip(
                      text: tooltip,
                      maxWidth: math.max(30, size.width - 18),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlotTooltip extends StatelessWidget {
  const _PlotTooltip({required this.text, required this.maxWidth});

  final String text;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: workspaceBorder),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: _chartValueSize),
          ),
        ),
      ),
    ),
  );
}

typedef _PlotSelection = ({
  Offset offset,
  _PlotPoint point,
  _ChartSeries source,
});

_PlotSelection? _selectPoint(_ChartData data, Rect area, Offset pointer) {
  if (data.mode != _PlotMode.line &&
      data.mode != _PlotMode.scatter &&
      data.mode != _PlotMode.histogram) {
    return null;
  }
  _PlotSelection? best;
  var distance = data.mode == _PlotMode.scatter ? 600.0 : double.infinity;
  final x = data.x.at((pointer.dx - area.left) / area.width);
  for (final channel in data.series) {
    final points = switch (data.mode) {
      _PlotMode.scatter => channel.points,
      _PlotMode.histogram => [channel.points[data.x.bin(x, data.bins)]],
      _ => _nearbyPoints(channel.points, x),
    };
    for (final point in points) {
      final y = point.y;
      if (y == null || !data.x.contains(point.x) || !data.y.contains(y)) {
        continue;
      }
      final offset = Offset(
        area.left + data.x.fraction(point.x) * area.width,
        area.bottom - data.y.fraction(y) * area.height,
      );
      final next = (offset - pointer).distanceSquared;
      if (next >= distance) continue;
      distance = next;
      best = (offset: offset, point: point, source: channel);
    }
  }
  return best;
}

Iterable<_PlotPoint> _nearbyPoints(List<_PlotPoint> points, double x) sync* {
  var begin = 0;
  var end = points.length;
  while (begin < end) {
    final middle = (begin + end) ~/ 2;
    if (points[middle].x < x) {
      begin = middle + 1;
    } else {
      end = middle;
    }
  }
  if (begin < points.length) yield points[begin];
  if (begin > 0) yield points[begin - 1];
}
