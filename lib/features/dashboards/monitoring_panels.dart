import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'panel_visualization.dart';

class MonitoringPanel extends StatelessWidget {
  const MonitoringPanel({
    required this.title,
    required this.language,
    required this.series,
    this.type = 'timeseries',
    this.unit,
    this.height = 192,
    this.maximum,
    this.available = true,
    this.showHistory = false,
    this.statisticsTable = false,
    super.key,
  });

  final String title;
  final String language;
  final List<DashboardSeries> series;
  final String type;
  final String? unit;
  final double height;
  final double? maximum;
  final bool available;
  final bool showHistory;
  final bool statisticsTable;

  @override
  Widget build(BuildContext context) => DetailSection(
    title: title,
    child: SizedBox(
      height: height,
      child: available && series.any((source) => source.points.isNotEmpty)
          ? showHistory
                ? Column(
                    children: [
                      SizedBox(height: 52, child: _plot(type)),
                      const SizedBox(height: 8),
                      Expanded(child: _plot('timeseries')),
                    ],
                  )
                : _plot(type)
          : Center(
              child: Text(
                available
                    ? localized(
                        language,
                        'Нет данных за период',
                        'No data in this range',
                      )
                    : localized(
                        language,
                        'Источник недоступен',
                        'Source unavailable',
                      ),
                style: const TextStyle(color: workspaceSecondary),
              ),
            ),
    ),
  );

  Widget _plot(String type) => PanelVisualization(
    key: statisticsTable && key != null ? PageStorageKey((key, type)) : null,
    type: type,
    series: series,
    unit: unit,
    minimum: type == 'timeseries' ? 0 : null,
    maximum: maximum,
    language: language,
    showTime: type != 'stat' && type != 'category-bars',
    showSource:
        statisticsTable || series.length > 1 || type == 'series-heatmap',
    statisticsTable: statisticsTable,
  );
}

class MonitoringPanels extends StatelessWidget {
  const MonitoringPanels({
    required this.panels,
    this.maxColumns = 2,
    this.minWidth = 290,
    super.key,
  });

  final List<Widget> panels;
  final int maxColumns;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
          .floor()
          .clamp(1, maxColumns);
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final panel in panels) SizedBox(width: width, child: panel),
        ],
      );
    },
  );
}

String monitoringTime(DateTime time) {
  final local = time.toLocal();
  String pad(int part) => part.toString().padLeft(2, '0');
  return '${pad(local.day)}.${pad(local.month)}.${local.year} · '
      '${pad(local.hour)}:${pad(local.minute)}';
}
