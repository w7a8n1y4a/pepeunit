import 'package:flutter/material.dart';

import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';
import 'dashboard_editor_chrome.dart';

IconData dashboardVisualizationIcon(String type) =>
    _visualizations[type]?.icon ?? Icons.insert_chart_outlined;

class DashboardVisualizationPicker extends StatelessWidget {
  const DashboardVisualizationPicker({
    required this.language,
    required this.selected,
    required this.supports,
    super.key,
  });

  final String language;
  final String selected;
  final bool Function(String) supports;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      constraints: const BoxConstraints(maxWidth: 1050),
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: 1050,
        height: (MediaQuery.sizeOf(context).height * .9).clamp(280, 810),
        child: WorkspaceSurface(
          padding: const EdgeInsets.all(16),
          opacity: modalFillOpacity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        localized(language, 'Тип графика', 'Chart type'),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: localized(language, 'Закрыть', 'Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    const gap = 10.0;
                    final columns = bounds.maxWidth >= 630 ? 2 : 1;
                    final width =
                        (bounds.maxWidth - (columns - 1) * gap) / columns;
                    return SingleChildScrollView(
                      primary: true,
                      child: Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final item in panelTypes)
                            SizedBox(
                              width: width,
                              child: _choice(context, item.value),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choice(BuildContext context, String type) {
    final style = _visualizations[type]!;
    final enabled = supports(type);
    final current = selected == type;
    final subtitle = enabled
        ? localized(language, style.ru, style.en)
        : switch (type) {
            'xychart' => localized(
              language,
              'Нужны числовые координаты X и Y',
              'Numeric X and Y coordinates are required',
            ),
            'piechart' => localized(
              language,
              'Выберите число, массив чисел или объект с числовыми полями',
              'Choose a number, a numeric array or an object with numeric fields',
            ),
            'image' => localized(
              language,
              'Выберите один источник с Base64',
              'Choose one source with Base64 data',
            ),
            _ => localized(
              language,
              'Выберите числовое поле источника',
              'Choose a numeric source field',
            ),
          };
    const shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
    );
    return Material(
      type: MaterialType.transparency,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        enabled: enabled,
        selected: current,
        selectedColor: Colors.white,
        selectedTileColor: dashboardEditorAccent.withValues(alpha: .18),
        hoverColor: dashboardEditorAccent.withValues(alpha: .12),
        focusColor: dashboardEditorAccent.withValues(alpha: .18),
        splashColor: dashboardEditorAccent.withValues(alpha: .22),
        autofocus: current && enabled,
        minTileHeight: 78,
        shape: shape,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Icon(style.icon, size: 25),
        title: Text(
          panelTypeLabel(type, language: language),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 15)),
        trailing: current ? const Icon(Icons.check) : null,
        onTap: enabled ? () => Navigator.pop(context, type) : null,
      ),
    );
  }
}

const _visualizations = <String, ({IconData icon, String ru, String en})>{
  'image': (
    icon: Icons.image_outlined,
    ru: 'Последнее изображение PNG или JPEG из строки Base64',
    en: 'Latest PNG or JPEG image from a Base64 value',
  ),
  'timeseries': (
    icon: Icons.show_chart,
    ru: 'Числовые значения на шкале времени',
    en: 'Numeric readings on a time axis',
  ),
  'barchart': (
    icon: Icons.bar_chart,
    ru: 'Числовые значения столбцами по времени',
    en: 'Numeric readings as bars over time',
  ),
  'stat': (
    icon: Icons.pin_outlined,
    ru: 'Последнее значение или число записей',
    en: 'Latest value or number of samples',
  ),
  'gauge': (
    icon: Icons.speed_outlined,
    ru: 'Последнее число на круговой шкале',
    en: 'Latest number on a dial',
  ),
  'bargauge': (
    icon: Icons.linear_scale,
    ru: 'Последнее число на линейной шкале',
    en: 'Latest number on a linear scale',
  ),
  'table': (
    icon: Icons.table_rows_outlined,
    ru: 'Значения в строках с настраиваемыми колонками',
    en: 'Rows of values with configurable columns',
  ),
  'piechart': (
    icon: Icons.pie_chart_outline,
    ru: 'Доли последних неотрицательных значений в одной единице',
    en: 'Shares of the latest nonnegative values in the same unit',
  ),
  'state-timeline': (
    icon: Icons.view_timeline_outlined,
    ru: 'Каждое состояние длится до следующего',
    en: 'Each state lasts until the next',
  ),
  'status-history': (
    icon: Icons.grid_on,
    ru: 'Отдельная отметка для каждого значения',
    en: 'One mark for each recorded state',
  ),
  'heatmap': (
    icon: Icons.blur_on,
    ru: 'Частота значений в разные моменты',
    en: 'Frequency of values over time',
  ),
  'histogram': (
    icon: Icons.equalizer,
    ru: 'Число значений в каждом диапазоне',
    en: 'Number of readings in each range',
  ),
  'text': (
    icon: Icons.short_text,
    ru: 'Последнее сообщение каждого источника',
    en: 'Latest message from each source',
  ),
  'logs': (
    icon: Icons.receipt_long_outlined,
    ru: 'Сообщения журнала и время записи',
    en: 'Log messages and timestamps',
  ),
  'candlestick': (
    icon: Icons.candlestick_chart_outlined,
    ru: 'Минимум, максимум и границы интервала',
    en: 'Lowest, highest, opening and closing values',
  ),
  'hourly-heatmap': (
    icon: Icons.calendar_view_week_outlined,
    ru: 'Числовые значения по дням и часам',
    en: 'Numeric readings by day and hour',
  ),
  'trend': (
    icon: Icons.trending_up,
    ru: 'Линия общего изменения значений',
    en: 'Overall change in numeric values',
  ),
  'xychart': (
    icon: Icons.scatter_plot_outlined,
    ru: 'Точки по двум числовым координатам',
    en: 'Points on two numeric axes',
  ),
};
