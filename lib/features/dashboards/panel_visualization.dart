import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_chart_transforms.dart';
import '../../dashboards/dashboard_units.dart';
import '../../dashboards/dashboard_values.dart';
import '../../locale/languages.dart';
import '../code/code_view.dart' show codeMono;
import '../units/unit_panels.dart' show logLevelColor;
import '../workspace/workspace_page.dart';
import 'dashboard_image.dart';

part 'panel_chart_plot.dart';
part 'panel_chart_shapes.dart';
part 'panel_monitoring_shapes.dart';

const _chartAxisSize = 12.0;
const _chartLabelSize = 13.0;
const _chartValueSize = 16.0;

/// Displays the available DataPipe samples in the space assigned by the board.
class PanelVisualization extends StatefulWidget {
  const PanelVisualization({
    required this.type,
    required this.series,
    required this.language,
    this.unit,
    this.valueFormat,
    this.xTransform,
    this.yTransform,
    this.minimum,
    this.maximum,
    this.start,
    this.end,
    this.statistic = 'last',
    this.showTime = true,
    this.showSource = false,
    this.showLegend = true,
    this.imageFormat = DashboardImageFormat.png,
    this.colors,
    this.paletteOffset = 0,
    this.showNotice = true,
    this.statisticsTable = false,
    super.key,
  });

  final String type;
  final List<DashboardSeries> series;
  final String language;
  final String? unit;
  final DashboardValueFormat? valueFormat;
  final DashboardValueTransform? xTransform;
  final DashboardValueTransform? yTransform;
  final double? minimum;
  final double? maximum;
  final DateTime? start;
  final DateTime? end;
  final String statistic;
  final bool showTime;
  final bool showSource;
  final bool showLegend;
  final DashboardImageFormat imageFormat;
  final DashboardColors? colors;
  final int paletteOffset;
  final bool showNotice;
  final bool statisticsTable;

  bool get _countsSamples => type == 'stat' && statistic == 'count';

  bool _hasSamples(DashboardSeries source) =>
      _countsSamples ? source.sampleCount != null : source.points.isNotEmpty;

  Widget? buildNotice(BuildContext context) {
    final available = series.where(_hasSamples);
    if (available.isEmpty) return null;
    final unavailable = [
      for (final source in series)
        if (source.error != null) source.name,
    ];
    final truncated =
        !_countsSamples && available.any((source) => source.truncated);
    if (unavailable.isEmpty && !truncated) return null;
    final names = unavailable.join(', ');
    final notices = [
      if (unavailable.isNotEmpty)
        localized(
          language,
          'Недоступные источники — $names',
          'Unavailable sources — $names',
        ),
      if (truncated)
        localized(
          language,
          'Показана часть записей. Сократите период для подробностей.',
          'Some samples are shown. Shorten the range for more detail.',
        ),
    ];
    return Tooltip(
      message: notices.join('\n'),
      child: SizedBox.square(
        dimension: 22,
        child: Icon(
          Icons.info_outline,
          color: unavailable.isEmpty
              ? workspaceSecondary
              : Theme.of(context).colorScheme.error,
          size: 15,
        ),
      ),
    );
  }

  @override
  State<PanelVisualization> createState() => _PanelVisualizationState();
}

class _PanelVisualizationState extends State<PanelVisualization> {
  DashboardChartTransforms? _transforms;
  Future<DashboardUnits>? _units;
  DashboardUnits? _projectedUnits;
  List<_PlotSeries>? _available;
  var _invalidFormula = false;
  var _incompatibleUnits = false;
  late _PlotColors? _plotColors = _PlotColors.fromSettings(widget.colors);

  @override
  void initState() {
    super.initState();
    _configureTransforms();
  }

  void _configureTransforms() {
    _available = null;
    _units = null;
    _transforms = null;
    _invalidFormula = false;
    if (widget._countsSamples ||
        widget.xTransform == null && widget.yTransform == null) {
      return;
    }
    try {
      final transforms = DashboardChartTransforms(
        widget.xTransform,
        widget.type == 'xychart' ? widget.yTransform : null,
      );
      _transforms = transforms;
      if (transforms.convertsUnits) _units = DashboardUnits.load();
    } on FormatException {
      _invalidFormula = true;
    }
  }

  List<_PlotSeries> _prepareSeries(DashboardUnits? units) {
    final cached = _available;
    if (cached != null && identical(units, _projectedUnits)) return cached;
    _projectedUnits = units;
    final projected = _transforms?.project(
      widget.series,
      xy: widget.type == 'xychart',
      units: units,
    );
    _incompatibleUnits = projected?.incompatibleUnits == true;
    final series = projected?.series ?? widget.series;
    return _available = [
      for (final (index, input) in series.indexed)
        if (widget._hasSamples(input))
          _PlotSeries(
            input,
            unit: input.fixedUnit ? null : widget.unit,
            color: panelSeriesColor(widget.paletteOffset + index),
          ),
    ];
  }

  @override
  void didUpdateWidget(PanelVisualization oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.type != oldWidget.type ||
        widget.xTransform != oldWidget.xTransform ||
        widget.yTransform != oldWidget.yTransform ||
        widget._countsSamples != oldWidget._countsSamples) {
      _configureTransforms();
    }
    if (widget.unit != oldWidget.unit ||
        widget.paletteOffset != oldWidget.paletteOffset ||
        !listEquals(widget.series, oldWidget.series)) {
      _available = null;
    }
    if (widget.colors?.start != oldWidget.colors?.start ||
        widget.colors?.end != oldWidget.colors?.end) {
      _plotColors = _PlotColors.fromSettings(widget.colors);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    if (_invalidFormula) {
      return _PlotMessage(
        localized(language, 'Ошибка в формуле', 'Invalid formula'),
      );
    }
    if (_units case final units?) {
      return FutureBuilder<DashboardUnits>(
        future: units,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _PlotMessage(
              localized(
                language,
                'Не удалось загрузить единицы измерения',
                'Could not load units',
              ),
            );
          }
          final registry = snapshot.data;
          return registry == null
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _body(context, _prepareSeries(registry));
        },
      );
    }
    return _body(context, _prepareSeries(null));
  }

  Widget _body(BuildContext context, List<_PlotSeries> available) {
    final PanelVisualization(
      :type,
      :series,
      :language,
      :minimum,
      :maximum,
      :start,
      :end,
      :statistic,
      :showTime,
      :showSource,
      :showNotice,
    ) = widget;
    final countsSamples = widget._countsSamples;
    if (available.isEmpty) {
      return _PlotMessage(
        series.isEmpty
            ? localized(language, 'Добавьте источник IO', 'Add an IO source')
            : series.any((source) => source.error != null)
            ? localized(language, 'Источник недоступен', 'Source unavailable')
            : localized(
                language,
                'Нет данных за период',
                'No data in this range',
              ),
      );
    }

    final plotColors = _plotColors;
    final body = switch (type) {
      'category-bars' => _CategoryBars(available, language),
      'series-heatmap' => _SeriesHeatmap(available, language),
      'image' => DashboardImage(
        value: available.first.points.last.value,
        language: language,
        format: widget.imageFormat,
      ),
      'stat' || 'text' => _LatestValues(
        series: available,
        language: language,
        largeValue: type == 'stat',
        count: countsSamples,
        valueFormat: type == 'stat' ? widget.valueFormat : null,
        compact: type == 'stat' && series.length == 1,
        showTime: showTime && !countsSamples,
        showSource: showSource,
        colors: type == 'stat' ? plotColors : null,
        minimum: minimum,
        maximum: maximum,
      ),
      'table' || 'logs' => _HistoryList(
        series: available,
        language: language,
        table: type == 'table',
        showTime: showTime,
        showSource: showSource,
      ),
      'gauge' || 'bargauge' => _Gauges(
        series: available,
        language: language,
        minimum: minimum,
        maximum: maximum,
        circular: type == 'gauge',
        showSource: showSource,
        colors: plotColors,
      ),
      'piechart' => _PieChart(
        series: available,
        language: language,
        showSource: showSource,
        paletteOffset: widget.paletteOffset,
        fixedUnit: widget.xTransform?.unit != null,
      ),
      'state-timeline' || 'status-history' => _StateChart(
        series: available,
        language: language,
        start: start,
        end: end,
        intervals: type == 'state-timeline',
        showTime: showTime,
        showSource: showSource,
        paletteOffset: widget.paletteOffset,
      ),
      _ => _NumericChart(
        key: ValueKey(type),
        type: type,
        series: available,
        language: language,
        minimum: minimum,
        maximum: maximum,
        start: start,
        end: end,
        showTime: showTime,
        showSource: showSource,
        showLegend: widget.showLegend,
        colors: plotColors,
        xUnit: widget.xTransform?.unit,
        yUnit: widget.yTransform?.unit,
        paletteOffset: widget.paletteOffset,
        statisticsTable: widget.statisticsTable,
      ),
    };

    final notice = showNotice ? widget.buildNotice(context) : null;
    if (notice == null && !_incompatibleUnits) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice != null)
          Align(alignment: AlignmentDirectional.centerEnd, child: notice),
        if (_incompatibleUnits)
          Text(
            localized(
              language,
              'Несовместимые или неизвестные единицы источника',
              'Incompatible or unknown source units',
            ),
            style: const TextStyle(
              color: workspaceSecondary,
              fontSize: _chartAxisSize,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        Expanded(child: body),
      ],
    );
  }
}

const _seriesColors = [
  Color(0xFF89C9FF),
  Color(0xFFFFC678),
  Color(0xFF7EDAB4),
  Color(0xFFF7A2BF),
  Color(0xFFC5B3FF),
  Color(0xFFEDD685),
  Color(0xFFB2D18C),
  Color(0xFFFFAC91),
  Color(0xFFA8C3F7),
  Color(0xFFDCB7D7),
];

Color panelSeriesColor(int index) =>
    _seriesColors[index % _seriesColors.length];

int dashboardPaletteOffset(String panelUuid) =>
    (int.tryParse(panelUuid.split('-').first, radix: 16) ?? 0) %
    _seriesColors.length;

class _PlotColors {
  const _PlotColors(this.start, this.end);

  static _PlotColors? fromSettings(DashboardColors? colors) {
    if (colors == null || !dashboardColorValid(colors.start)) return null;
    final last = colors.end;
    if (last != null && !dashboardColorValid(last)) return null;
    Color parse(String hex) =>
        Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
    return _PlotColors(parse(colors.start), last == null ? null : parse(last));
  }

  final Color start;
  final Color? end;

  Color at(double fraction) {
    final last = end;
    if (last == null) return start;
    return Color.lerp(start, last, fraction.clamp(0.0, 1.0))!;
  }
}

class _PlotSeries {
  _PlotSeries(this.source, {required String? unit, required this.color})
    : unitOverride = unit,
      unit = unit ?? source.unit;

  final DashboardSeries source;
  final String? unitOverride;
  final String? unit;
  final Color color;
  late final List<DashboardPoint> points = _chronologicalPoints(source.points);

  final _stateLabels = <String, List<String?>>{};

  String get name => source.name;
  late final bool hasNumbers = points.any((point) {
    final value = point.value;
    return value is List
        ? value.any((item) => item is num && item.isFinite)
        : number(value) != null;
  });

  double? number(Object? value) => _numericValue(value)?.toDouble();

  List<String?> stateLabels(String language) => _stateLabels.putIfAbsent(
    language,
    () => [
      for (final point in points)
        if (point.value == null) null else displayValue(point.value, language),
    ],
  );

  _Range bounds(double? minimum, double? maximum) => _Range.enclosing(
    points.map((point) => number(point.value)).whereType<double>(),
    minimum: minimum,
    maximum: maximum,
    pad: true,
  );

  num? _numericValue(Object? value) {
    if (value is bool) return value ? 1 : 0;
    if (value is num) return value.isFinite ? value : null;
    if (value is String &&
        switch (source.dataType) {
          'number' || 'int' || 'float' => true,
          _ => false,
        }) {
      final parsed = num.tryParse(value);
      return parsed != null && parsed.isFinite ? parsed : null;
    }
    return null;
  }

  String displayValue(Object? value, String language) {
    final numeric = value is bool ? null : _numericValue(value);
    if (numeric != null) {
      return dashboardNumberLabel(
        numeric,
        language: language,
        unit: unit,
        fixedUnit: source.fixedUnit,
      );
    }
    return switch (value) {
      null => '—',
      true => localized(language, 'Да', 'True'),
      false => localized(language, 'Нет', 'False'),
      List values =>
        '[${values.map((item) => displayValue(item, language)).join('; ')}]',
      String string => string,
      _ => jsonEncode(value),
    };
  }
}

List<DashboardPoint> _chronologicalPoints(List<DashboardPoint> points) {
  // Dashboard data normally arrives in timestamp order.
  for (var index = 1; index < points.length; index++) {
    if (points[index].time.isBefore(points[index - 1].time)) {
      return [...points]..sort((a, b) => a.time.compareTo(b.time));
    }
  }
  return points;
}

class _PlotMessage extends StatelessWidget {
  const _PlotMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: workspaceSecondary,
        fontSize: _chartLabelSize,
      ),
    ),
  );
}

class _LatestValues extends StatelessWidget {
  const _LatestValues({
    required this.series,
    required this.language,
    required this.largeValue,
    required this.count,
    required this.valueFormat,
    required this.compact,
    required this.showTime,
    required this.showSource,
    required this.colors,
    required this.minimum,
    required this.maximum,
  });

  final List<_PlotSeries> series;
  final String language;
  final bool largeValue;
  final bool count;
  final DashboardValueFormat? valueFormat;
  final bool compact;
  final bool showTime;
  final bool showSource;
  final _PlotColors? colors;
  final double? minimum;
  final double? maximum;

  @override
  Widget build(BuildContext context) {
    final countRange = count && colors?.end != null
        ? _Range.enclosing(
            series.map((source) => source.source.sampleCount!.toDouble()),
            minimum: minimum,
            maximum: maximum,
          )
        : null;
    if (series.length == 1) {
      final source = series.single;
      if (largeValue && (compact || (!showTime && !showSource))) {
        final value = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          child: FittedBox(
            child: Text(
              _value(source),
              maxLines: 1,
              style: TextStyle(
                color: _valueColor(source, countRange),
                fontSize: _chartValueSize,
                fontWeight: FontWeight.w600,
                height: .9,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
          ),
        );
        final caption = [
          if (showSource) source.name,
          if (showTime && !count) _localTimestamp(source.points.last.time),
        ].join(' · ');
        if (caption.isEmpty) return value;
        return LayoutBuilder(
          builder: (context, constraints) {
            final scaler = MediaQuery.textScalerOf(context);
            if (constraints.maxWidth < scaler.scale(180) ||
                constraints.maxHeight < scaler.scale(94)) {
              return Tooltip(message: caption, child: value);
            }
            return Column(
              children: [
                Expanded(child: value),
                Tooltip(
                  message: caption,
                  child: Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: workspaceSecondary,
                      fontSize: _chartAxisSize,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      }
      final entry = _entry(source, countRange);
      return Center(
        child: SingleChildScrollView(
          primary: false,
          child: largeValue ? entry : SelectionArea(child: entry),
        ),
      );
    }
    final list = ListView.separated(
      primary: false,
      addRepaintBoundaries: false,
      padding: EdgeInsets.zero,
      itemCount: series.length,
      itemBuilder: (context, index) => _entry(series[index], countRange),
      separatorBuilder: (context, index) => const Divider(height: 12),
    );
    return largeValue ? list : SelectionArea(child: list);
  }

  String _value(_PlotSeries source) {
    if (count) return source.source.sampleCount!.toString();
    final value = source.points.last.value;
    final format = valueFormat;
    if (format == null) return source.displayValue(value, language);
    final milliseconds = value is bool ? null : source._numericValue(value);
    if (milliseconds == null ||
        milliseconds < 0 ||
        milliseconds > 8640000000000000) {
      return '—';
    }
    switch (format) {
      case DashboardValueFormat.dateTimeMs:
        final time = DateTime.fromMillisecondsSinceEpoch(
          milliseconds.toInt(),
          isUtc: true,
        );
        return '${time.year}-${_pad(time.month)}-${_pad(time.day)} '
            '${_pad(time.hour)}:${_pad(time.minute)}:${_pad(time.second)} UTC';
      case DashboardValueFormat.durationMs:
        final seconds = milliseconds ~/ 1000;
        final days = seconds ~/ 86400;
        final hours = seconds ~/ 3600 % 24;
        final minutes = seconds ~/ 60 % 60;
        return [
          if (days > 0) '${days}d',
          if (days > 0 || hours > 0) '${hours}h',
          if (days > 0 || hours > 0 || minutes > 0) '${minutes}m',
          '${seconds % 60}s',
        ].join(' ');
    }
  }

  Color _valueColor(_PlotSeries source, _Range? countRange) {
    final palette = colors;
    if (palette == null) return source.color;
    if (palette.end == null) return palette.start;
    final value = count
        ? source.source.sampleCount!.toDouble()
        : source.number(source.points.last.value);
    if (value == null) return source.color;
    final range = countRange ?? source.bounds(minimum, maximum);
    return palette.at(range.fraction(value));
  }

  Widget _entry(_PlotSeries source, _Range? countRange) {
    final value = _value(source);
    final caption = count
        ? localized(language, 'Записей за период', 'Samples in this range')
        : showTime
        ? _localTimestamp(source.points.last.time)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showSource)
            Text(
              source.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: workspaceSecondary,
                fontSize: _chartLabelSize,
              ),
            ),
          if (largeValue)
            FittedBox(
              alignment: AlignmentDirectional.centerStart,
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  color: _valueColor(source, countRange),
                  fontSize: _chartValueSize,
                ),
              ),
            )
          else
            _DashboardValueText(value: source.points.last.value, plain: value),
          if (caption != null)
            Text(
              caption,
              style: const TextStyle(
                color: workspaceSecondary,
                fontSize: _chartAxisSize,
              ),
            ),
        ],
      ),
    );
  }
}

class _DashboardValueText extends StatelessWidget {
  const _DashboardValueText({required this.value, required this.plain});

  final Object? value;
  final String plain;

  @override
  Widget build(BuildContext context) {
    final structured = dashboardStructuredText(value);
    return Text(
      structured ?? plain,
      style: structured == null
          ? const TextStyle(fontSize: _chartLabelSize)
          : codeMono(_chartAxisSize),
    );
  }
}

class _HistoryList extends StatefulWidget {
  const _HistoryList({
    required this.series,
    required this.language,
    required this.table,
    required this.showTime,
    required this.showSource,
  });

  final List<_PlotSeries> series;
  final String language;
  final bool table;
  final bool showTime;
  final bool showSource;

  @override
  State<_HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends State<_HistoryList> {
  Map<String, List<_LogEntry>> _logBatches = const {};
  late List<_HistoryEntry> _rows = _prepareRows();

  @override
  void didUpdateWidget(_HistoryList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.series != oldWidget.series || widget.table != oldWidget.table) {
      _rows = _prepareRows();
    }
  }

  List<_HistoryEntry> _prepareRows() {
    // Keep parsed batches only while their samples are in the fetched window.
    // A live refresh usually changes just the newest batches.
    final batches = <String, List<_LogEntry>>{};
    final rows = <_HistoryEntry>[];
    for (final source in widget.series) {
      for (final point in source.points) {
        final value = point.value;
        final entries = widget.table
            ? const <_LogEntry>[]
            : value is String
            ? batches.putIfAbsent(
                value,
                () => _logBatches[value] ?? _readLogEntries(value),
              )
            : _readLogEntries(value);
        if (entries.isEmpty) {
          rows.add((
            source: source,
            time: point.time,
            value: value,
            level: null,
          ));
        } else {
          for (final (index, entry) in entries.indexed) {
            rows.add((
              source: source,
              time: entry.time ?? point.time.add(Duration(seconds: index)),
              value: entry.text,
              level: entry.level,
            ));
          }
        }
      }
    }
    _logBatches = batches;
    final order = List.generate(rows.length, (index) => index)
      ..sort((a, b) {
        final byTime = rows[b].time.compareTo(rows[a].time);
        return byTime == 0 ? b.compareTo(a) : byTime;
      });
    return [for (final index in order) rows[index]];
  }

  @override
  Widget build(BuildContext context) {
    final _HistoryList(:table, :showTime, :showSource, :language) = widget;
    final rows = _rows;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            table &&
            (showTime || showSource) &&
            constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(340);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (columns)
              _row(
                showTime ? localized(language, 'Время', 'Time') : null,
                showSource ? localized(language, 'Источник', 'Source') : null,
                Text(
                  localized(language, 'Значение', 'Value'),
                  style: const TextStyle(fontSize: _chartAxisSize),
                ),
                color: workspaceSecondary,
              ),
            Expanded(
              child: SelectionArea(
                child: ListView.separated(
                  primary: false,
                  addRepaintBoundaries: false,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(96),
                  reverse: !table,
                  padding: EdgeInsets.zero,
                  itemCount: rows.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final time = showTime ? _localTimestamp(row.time) : null;
                    final name = showSource ? row.source.name : null;
                    final value = row.source.displayValue(row.value, language);
                    if (!table) return _log(row, time, name, value);
                    final content = _DashboardValueText(
                      value: row.value,
                      plain: value,
                    );
                    if (columns) {
                      return _row(time, name, content, color: row.source.color);
                    }
                    final caption = [?time, ?name].join(' · ');
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (caption.isNotEmpty)
                            Text(
                              caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: row.source.color,
                                fontSize: _chartAxisSize,
                              ),
                            ),
                          content,
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _row(
    String? time,
    String? name,
    Widget value, {
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        spacing: 6,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (time != null)
            Expanded(
              flex: 3,
              child: Text(
                time,
                style: const TextStyle(fontSize: _chartAxisSize),
              ),
            ),
          if (name != null)
            Expanded(
              flex: 2,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: _chartAxisSize),
              ),
            ),
          Expanded(flex: 6, child: value),
        ],
      ),
    );
  }

  Widget _log(_HistoryEntry row, String? time, String? name, String value) {
    final caption = [?time, ?name].join(' · ');
    final level = row.level;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Text.rich(
        TextSpan(
          children: [
            if (caption.isNotEmpty)
              TextSpan(
                text: '$caption  ',
                style: const TextStyle(color: workspaceSecondary),
              ),
            if (level != null)
              TextSpan(
                text: '${_logLevel(level, widget.language)}  ',
                style: TextStyle(
                  color: logLevelColor(level),
                  fontWeight: FontWeight.w600,
                ),
              ),
            TextSpan(text: value),
          ],
        ),
        style: const TextStyle(fontSize: _chartLabelSize, height: 1.24),
      ),
    );
  }
}

typedef _HistoryEntry = ({
  _PlotSeries source,
  DateTime time,
  Object? value,
  String? level,
});

typedef _LogEntry = ({DateTime? time, String level, String text});

List<_LogEntry> _readLogEntries(Object? raw) {
  final value = _structuredValue(raw);
  final entries = value is List ? value : [value];
  final result = <_LogEntry>[];
  for (final entry in entries) {
    if (entry is! Map ||
        entry['level'] is! String ||
        entry['text'] is! String) {
      return const [];
    }
    result.add((
      time: _logTime(entry['create_datetime']),
      level: entry['level'] as String,
      text: entry['text'] as String,
    ));
  }
  return result;
}

final _logTimestamp = RegExp(
  r'^(\d{4}-\d{2}-\d{2})[Tt ]'
  r'((?:[01]\d|2[0-3]):[0-5]\d:(?:[0-5]\d|60)(?:\.\d+)?)'
  r'([Zz]|[+-](?:[01]\d|2[0-3]):[0-5]\d)?$',
);

DateTime? _logTime(Object? value) {
  if (value is! String) return null;
  final match = _logTimestamp.firstMatch(value.trim());
  if (match == null) return null;
  final date = match[1]!;
  final day = DateTime.tryParse('${date}T00:00:00Z');
  // Dart accepts overflowing dates such as February 30.
  if (day == null || !day.toIso8601String().startsWith(date)) return null;
  final time = DateTime.tryParse('${date}T${match[2]}${match[3] ?? 'Z'}');
  return time != null && time.year >= 2020 ? time : null;
}

Object? _structuredValue(Object? value) {
  if (value is! String) return value;
  final text = value.trimLeft();
  if (!text.startsWith('[') && !text.startsWith('{')) return value;
  try {
    return jsonDecode(text);
  } on FormatException {
    return value;
  }
}

String _logLevel(String level, String language) =>
    switch (level.toLowerCase()) {
      'debug' => localized(language, 'Отладка', 'Debug'),
      'info' => localized(language, 'Инфо', 'Info'),
      'warning' => localized(language, 'Предупр.', 'Warn'),
      'error' => localized(language, 'Ошибка', 'Error'),
      'critical' => localized(language, 'Крит.', 'Critical'),
      _ => level,
    };

String _timestampLabel(DateTime value) {
  final time = value.toLocal();
  final fraction = time.millisecond == 0
      ? ''
      : '.${time.millisecond.toString().padLeft(3, '0')}';
  return '${_pad(time.day)}.${_pad(time.month)}.${time.year} '
      '${_pad(time.hour)}:${_pad(time.minute)}:${_pad(time.second)}$fraction ${_utcOffsetLabel(time)}';
}

String _localTimestamp(DateTime value) {
  final time = value.toLocal();
  return '${_pad(time.day)}.${_pad(time.month)}.${time.year} '
      '${_pad(time.hour)}:${_pad(time.minute)}:${_pad(time.second)}';
}

String _utcOffsetLabel(DateTime time) {
  final offset = time.timeZoneOffset.inMinutes;
  if (offset == 0) return 'UTC';
  final minutes = offset.abs();
  return 'UTC${offset > 0 ? '+' : '−'}${_pad(minutes ~/ 60)}:${_pad(minutes % 60)}';
}

String _pad(int value) => value.toString().padLeft(2, '0');
