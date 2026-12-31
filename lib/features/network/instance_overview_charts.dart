import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_values.dart';
import '../../hive/hex_scene.dart';
import '../../instances/overview_resources.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../dashboards/monitoring_panels.dart';
import '../dashboards/panel_visualization.dart';
import '../workspace/detail_layout.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';

typedef _Metric<T> = (
  String id,
  String name,
  String unit,
  num? Function(T) read,
);

class InstanceOverviewCharts extends StatelessWidget {
  const InstanceOverviewCharts({
    required this.language,
    required this.resources,
    super.key,
  });

  final String language;
  final InstanceOverviewResources resources;

  static const _hour = Duration(hours: 1);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [_loadChart(), _activityChart()],
  );

  Widget _loadChart() {
    final metrics = <_Metric<InstanceLoadHour>>[
      ('cpu', 'CPU', '%', (row) => row.cpuPercent),
      ('ram', 'RAM', '%', (row) => row.ramPercent),
      (
        'network',
        _text('Сеть', 'Network'),
        '%',
        (row) => row.networkWidthPercent,
      ),
      ('postgres', 'PostgreSQL', '%', (row) => row.pgDiskPercent),
      ('clickhouse', 'ClickHouse', '%', (row) => row.ccDiskPercent),
    ];
    final hours = resources.instanceLoad.toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final series = _hourlySeries(hours, (row) => row.timestamp, metrics);
    final peak = series
        .expand((item) => item.points)
        .map((point) => point.value)
        .whereType<num>()
        .fold<num>(100, math.max);
    final latest = hours.lastOrNull;
    final timestamp = latest == null
        ? null
        : '${_text('Последний час с данными', 'Last recorded hour')} · '
              '${monitoringTime(latest.timestamp)}';
    return DetailSection(
      title: _text('Ресурсы инстанса', 'Instance resources'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          WorkspaceStatisticsStrip(
            id: 'instance-resource',
            tiles: [
              for (final (index, (id, label, unit, read)) in metrics.indexed)
                StatisticsTile(
                  id: id,
                  label: label,
                  value: _usageLabel(
                    latest == null ? null : _valid(read(latest)),
                    unit,
                  ),
                  color: panelSeriesColor(index),
                  hint: timestamp,
                ),
            ],
          ),
          _withMeasurements(
            _plot([
              ...series,
              if (peak > 100)
                DashboardSeries(
                  unitIoUuid: 'limit',
                  name: _text('Предел', 'Limit'),
                  unit: '%',
                  points: [
                    DashboardPoint(time: resources.rangeStart, value: 100),
                    DashboardPoint(time: resources.rangeEnd, value: 100),
                  ],
                ),
            ], maximum: (peak / 10).ceil() * 10.0),
            _loadTable(series),
          ),
        ],
      ),
    );
  }

  Widget _loadTable(List<DashboardSeries> series) => Table(
    columnWidths: const {0: FlexColumnWidth(2)},
    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
    border: const TableBorder(
      horizontalInside: BorderSide(color: workspaceBorder),
    ),
    children: [
      TableRow(
        children: [
          for (final (index, heading) in [
            _text('Метрика', 'Metric'),
            _text('Мин.', 'Min'),
            _text('Посл.', 'Last'),
            _text('Макс.', 'Max'),
          ].indexed)
            Semantics(
              header: true,
              child: _tableCell(
                heading,
                numeric: index != 0,
                color: workspaceSecondary,
              ),
            ),
        ],
      ),
      for (final (index, source) in series.indexed)
        _loadRow(source, panelSeriesColor(index)),
    ],
  );

  TableRow _loadRow(DashboardSeries source, Color color) {
    final values = source.points.map((point) => point.value).whereType<num>();
    final measurements = values.isEmpty
        ? const <num?>[null, null, null]
        : [values.reduce(math.min), values.last, values.reduce(math.max)];
    return TableRow(
      children: [
        _tableCell(source.name, color: color),
        for (final usage in measurements)
          _tableCell(
            _usageLabel(usage, source.unit),
            numeric: true,
            color: usage != null && usage > 100 ? errorColor : null,
          ),
      ],
    );
  }

  String _usageLabel(num? usage, String? unit) => usage == null
      ? '—'
      : dashboardNumberLabel(usage, language: language, unit: unit);

  Widget _activityChart() {
    final metrics = <_Metric<InstanceDeviceActivityHour>>[
      (
        'mqtt-messages',
        _text('Входящие сообщения MQTT', 'Incoming MQTT messages'),
        _text('сообщ./s', 'msg/s'),
        (row) => row.requests / _hour.inSeconds,
      ),
    ];
    final hours = resources.deviceActivity.toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final series = _hourlySeries(hours, (row) => row.timestamp, metrics);
    return DetailSection(
      title: _text(
        'Активность I/O инстанса · 7 дней',
        'Instance I/O activity · 7 days',
      ),
      child: _plot(series),
    );
  }

  Widget _withMeasurements(Widget graph, Widget table) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < layoutTextScalerOf(context).scale(680)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [graph, table],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 24,
        children: [
          Expanded(flex: 3, child: graph),
          Expanded(flex: 2, child: table),
        ],
      );
    },
  );

  Widget _tableCell(String text, {bool numeric = false, Color? color}) =>
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(numeric ? 6 : 0, 4, 0, 4),
        child: Text(
          text,
          textAlign: numeric ? TextAlign.end : TextAlign.start,
          style: TextStyle(color: color, fontSize: 14),
        ),
      );

  Widget _plot(List<DashboardSeries> series, {double? maximum}) {
    final hasData = series.any((source) => source.points.isNotEmpty);
    return SizedBox(
      height: hasData ? 246 : 76,
      child: !hasData
          ? Center(
              child: Text(
                _text('Нет данных за период', 'No data in this range'),
                style: const TextStyle(color: workspaceSecondary),
                textAlign: TextAlign.center,
              ),
            )
          : PanelVisualization(
              type: 'timeseries',
              series: series,
              language: language,
              minimum: 0,
              maximum: maximum,
              start: resources.rangeStart,
              end: resources.rangeEnd,
              showSource: true,
              showLegend: false,
            ),
    );
  }

  String _text(String ru, String en) => localized(language, ru, en);
}

List<DashboardSeries> _hourlySeries<T>(
  List<T> ordered,
  DateTime Function(T) timestamp,
  List<_Metric<T>> metrics,
) => [
  for (final (id, name, unit, read) in metrics)
    DashboardSeries(
      unitIoUuid: id,
      name: name,
      unit: unit,
      points: _points(ordered, timestamp, read),
    ),
];

List<DashboardPoint> _points<T>(
  List<T> rows,
  DateTime Function(T) timestamp,
  num? Function(T) read,
) {
  final points = <DashboardPoint>[];
  DateTime? previous;
  for (final row in rows) {
    final time = timestamp(row);
    final nextHour = previous?.add(InstanceOverviewCharts._hour);
    if (nextHour != null && time.isAfter(nextHour)) {
      points.add(DashboardPoint(time: nextHour, value: null));
    }
    points.add(DashboardPoint(time: time, value: _valid(read(row))));
    previous = time;
  }
  return points.any((point) => point.value != null) ? points : const [];
}

num? _valid(num? value) =>
    value != null && value.isFinite && value >= 0 ? value : null;
