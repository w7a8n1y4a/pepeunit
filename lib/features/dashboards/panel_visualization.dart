import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_values.dart';
import '../../locale/languages.dart';
import '../units/unit_panels.dart' show logLevelColor;
import '../workspace/workspace_page.dart';

part 'panel_chart_plot.dart';
part 'panel_chart_shapes.dart';

const _chartAxisSize = 17.0;
const _chartLabelSize = 18.0;
const _chartValueSize = 20.0;

/// Displays the available DataPipe samples in the space assigned by the board.
class PanelVisualization extends StatelessWidget {
  const PanelVisualization({
    required this.type,
    required this.series,
    required this.language,
    this.unit,
    this.minimum,
    this.maximum,
    this.start,
    this.end,
    this.statistic = 'last',
    this.showTime = true,
    this.showSource = true,
    this.colors,
    this.showNotice = true,
    super.key,
  });

  final String type;
  final List<DashboardSeries> series;
  final String language;
  final String? unit;
  final double? minimum;
  final double? maximum;
  final DateTime? start;
  final DateTime? end;
  final String statistic;
  final bool showTime;
  final bool showSource;
  final DashboardColors? colors;
  final bool showNotice;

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
  Widget build(BuildContext context) {
    final available = [
      for (final (index, input) in series.indexed)
        if (_hasSamples(input))
          _PlotSeries(
            input,
            unit: unit,
            color: _seriesColors[index % _seriesColors.length],
          ),
    ];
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

    final plotColors = _PlotColors.fromSettings(colors);
    final body = switch (type) {
      'stat' || 'text' => _LatestValues(
        series: available,
        language: language,
        largeValue: type == 'stat',
        count: _countsSamples,
        compact: type == 'stat' && series.length == 1,
        showTime: showTime && !_countsSamples,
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
      ),
      'state-timeline' || 'status-history' => _StateChart(
        series: available,
        language: language,
        start: start,
        end: end,
        intervals: type == 'state-timeline',
        showSource: showSource,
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
        colors: plotColors,
      ),
    };

    final notice = showNotice ? buildNotice(context) : null;
    if (notice == null) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(alignment: AlignmentDirectional.centerEnd, child: notice),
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
      unit = unit ?? source.unit,
      points = [...source.points]..sort((a, b) => a.time.compareTo(b.time));

  final DashboardSeries source;
  final String? unitOverride;
  final String? unit;
  final Color color;
  final List<DashboardPoint> points;

  String get name => source.name;
  bool get hasNumbers => points.any((point) {
    final value = point.value;
    return value is List
        ? value.any((item) => item is num && item.isFinite)
        : number(value) != null;
  });

  double? number(Object? value) => _numericValue(value)?.toDouble();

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
      return dashboardNumberLabel(numeric, language: language, unit: unit);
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
        return Padding(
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
      }
      return Center(
        child: SingleChildScrollView(
          primary: false,
          child: _entry(source, countRange),
        ),
      );
    }
    return ListView.separated(
      primary: false,
      padding: EdgeInsets.zero,
      itemCount: series.length,
      itemBuilder: (context, index) => _entry(series[index], countRange),
      separatorBuilder: (context, index) => const Divider(height: 12),
    );
  }

  String _value(_PlotSeries source) => count
      ? source.source.sampleCount!.toString()
      : source.displayValue(source.points.last.value, language);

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
        ? _timestampLabel(source.points.last.time)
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
            SelectableText(
              value,
              style: const TextStyle(fontSize: _chartValueSize),
            ),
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

class _HistoryList extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final rows = [
      for (final source in series)
        for (final point in source.points)
          ..._historyEntries(source, point, logs: !table),
    ];
    final order = List.generate(rows.length, (index) => index)
      ..sort((a, b) {
        final byTime = rows[b].time.compareTo(rows[a].time);
        return byTime == 0 ? b.compareTo(a) : byTime;
      });
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            table &&
            (showTime || showSource) &&
            constraints.maxWidth >=
                420 * MediaQuery.textScalerOf(context).scale(1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (columns)
              _row(
                showTime ? localized(language, 'Время', 'Time') : null,
                showSource ? localized(language, 'Источник', 'Source') : null,
                localized(language, 'Значение', 'Value'),
                color: workspaceSecondary,
              ),
            Expanded(
              child: ListView.separated(
                primary: false,
                reverse: !table,
                padding: EdgeInsets.zero,
                itemCount: rows.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = rows[order[index]];
                  final time = showTime ? _timestampLabel(row.time) : null;
                  final name = showSource ? row.source.name : null;
                  final value = row.source.displayValue(row.value, language);
                  if (columns) {
                    return _row(time, name, value, color: row.source.color);
                  }
                  final caption = [?time, ?name].join(' · ');
                  final level = row.level;
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 5,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (caption.isNotEmpty || level != null)
                          Text.rich(
                            TextSpan(
                              children: [
                                if (caption.isNotEmpty)
                                  TextSpan(
                                    text: level == null
                                        ? caption
                                        : '$caption · ',
                                  ),
                                if (level != null)
                                  TextSpan(
                                    text: _logLevel(level, language),
                                    style: TextStyle(
                                      color: logLevelColor(level),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                            style: TextStyle(
                              color: table
                                  ? row.source.color
                                  : workspaceSecondary,
                              fontSize: _chartAxisSize,
                            ),
                          ),
                        SelectableText(
                          value,
                          style: const TextStyle(fontSize: _chartLabelSize),
                        ),
                      ],
                    ),
                  );
                },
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
    String value, {
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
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
                style: TextStyle(color: color, fontSize: _chartAxisSize),
              ),
            ),
          Expanded(
            flex: 3,
            child: SelectableText(
              value,
              style: const TextStyle(fontSize: _chartLabelSize),
            ),
          ),
        ],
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

Iterable<_HistoryEntry> _historyEntries(
  _PlotSeries source,
  DashboardPoint point, {
  required bool logs,
}) sync* {
  if (logs) {
    final value = _structuredValue(point.value);
    final entries = value is List ? value : [value];
    if (entries.isNotEmpty &&
        entries.every(
          (entry) =>
              entry is Map &&
              entry['level'] is String &&
              entry['text'] is String,
        )) {
      for (final item in entries.cast<Map>()) {
        yield (
          source: source,
          time: _logTime(item['create_datetime']) ?? point.time,
          value: item['text'],
          level: item['level'] as String,
        );
      }
      return;
    }
  }
  yield (source: source, time: point.time, value: point.value, level: null);
}

DateTime? _logTime(Object? value) {
  if (value is! String) return null;
  final time = DateTime.tryParse(value);
  if (time == null || time.isUtc) return time;
  return DateTime.utc(
    time.year,
    time.month,
    time.day,
    time.hour,
    time.minute,
    time.second,
    time.millisecond,
    time.microsecond,
  );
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
      'info' => localized(language, 'Информация', 'Info'),
      'warning' => localized(language, 'Предупреждение', 'Warning'),
      'error' => localized(language, 'Ошибка', 'Error'),
      'critical' => localized(language, 'Критическая ошибка', 'Critical'),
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

String _utcOffsetLabel(DateTime time) {
  final offset = time.timeZoneOffset.inMinutes;
  if (offset == 0) return 'UTC';
  final minutes = offset.abs();
  return 'UTC${offset > 0 ? '+' : '−'}${_pad(minutes ~/ 60)}:${_pad(minutes % 60)}';
}

String _pad(int value) => value.toString().padLeft(2, '0');
