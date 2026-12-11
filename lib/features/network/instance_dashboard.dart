import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../instances/dashboard.dart';
import '../../locale/languages.dart';
import '../dashboards/monitoring_panels.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'instance_dashboard_logs.dart';
import 'instance_resources_page.dart';

class InstanceDashboardContent extends StatefulWidget {
  const InstanceDashboardContent({
    required this.owner,
    required this.onLimits,
    this.showResourceHistory = false,
    super.key,
  });

  final bool owner;
  final bool showResourceHistory;
  final VoidCallback onLimits;

  @override
  State<InstanceDashboardContent> createState() =>
      _InstanceDashboardContentState();
}

enum _Tab { backend, docker, emqx, logs, limits }

class _InstanceDashboardContentState extends State<InstanceDashboardContent> {
  late var _tab = widget.showResourceHistory ? _Tab.limits : _Tab.backend;
  var _window = '6h';
  Future<InstanceDashboard>? _metrics;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final tab = _tab;
    final metricsTab = switch (tab) {
      _Tab.backend || _Tab.docker || _Tab.emqx => true,
      _ => false,
    };
    String t(String ru, String en) => localized(language, ru, en);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        DetailSection(
          title: t('Панель мониторинга', 'Dashboard'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (item, label, icon) in [
                    (_Tab.backend, 'Backend', Icons.monitor_heart_outlined),
                    (_Tab.docker, 'Docker', Icons.view_in_ar_outlined),
                    (_Tab.emqx, 'EMQX', Icons.hub_outlined),
                    if (widget.owner) ...[
                      (
                        _Tab.logs,
                        t('Журналы', 'Logs'),
                        Icons.receipt_long_outlined,
                      ),
                      (
                        _Tab.limits,
                        t('История и лимиты', 'History and limits'),
                        Icons.speed,
                      ),
                    ],
                  ])
                    CatalogButton(
                      label: label,
                      icon: icon,
                      hint: 'dashboard-${item.name}',
                      selected: tab == item,
                      onPressed: () => setState(() => _tab = item),
                    ),
                ],
              ),
              if (tab != _Tab.limits)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (id, label) in [
                      ('1h', t('1 ч', '1 h')),
                      ('6h', t('6 ч', '6 h')),
                      ('24h', t('24 ч', '24 h')),
                      ('7d', t('7 дней', '7 days')),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _window == id,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() {
                              _window = id;
                              _metrics = null;
                            });
                          }
                        },
                      ),
                    if (metricsTab)
                      CatalogButton(
                        label: t('Обновить', 'Refresh'),
                        hint: 'dashboard-refresh',
                        icon: Icons.refresh,
                        onPressed: () => setState(() => _metrics = null),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (metricsTab)
          FutureBuilder(
            key: ValueKey(_window),
            future: _metrics ??= model.instanceDashboard(_window),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return CatalogError(
                  language: language,
                  error: '${snapshot.error}',
                  retry: () => setState(() => _metrics = null),
                );
              }
              final data = snapshot.data;
              if (data == null) return const LinearProgressIndicator();
              if (!data.prometheus) {
                return WorkspaceStatus(
                  label: t(
                    'Prometheus недоступен',
                    'Prometheus is unavailable',
                  ),
                );
              }
              final metrics = data.metrics.where(
                (metric) => metric.group == tab.name,
              );
              if (metrics.isEmpty) {
                return WorkspaceStatus(
                  label: t('Нет метрик за период', 'No metrics in this range'),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  MonitoringPanels(
                    panels: [
                      for (final metric in metrics)
                        if (metric.kind != 'heatmap') _metric(metric, language),
                    ],
                  ),
                  for (final metric in metrics)
                    if (metric.kind == 'heatmap') _metric(metric, language),
                ],
              );
            },
          ),
        if (widget.owner && tab == _Tab.logs)
          InstanceDashboardLogContent(window: _window),
        if (widget.owner && tab == _Tab.limits)
          InstanceResourcesContent(onLimits: widget.onLimits),
      ],
    );
  }
}

Widget _metric(InstanceDashboardMetric metric, String language) {
  final ratio = metric.unit == 'ratio';
  final showHistory = metric.group == 'docker' && metric.kind == 'stat';
  return MonitoringPanel(
    key: ValueKey(metric.id),
    title: language == 'ru'
        ? _titlesRu[metric.id] ?? metric.title
        : metric.title,
    language: language,
    available: metric.available,
    showHistory: showHistory,
    type: switch (metric.kind) {
      'stat' => 'stat',
      'heatmap' => 'series-heatmap',
      _ => 'timeseries',
    },
    height: switch (metric.kind) {
      'stat' when showHistory => 165,
      'stat' => 52,
      'heatmap' => (metric.series.length * 22.0 + 26).clamp(125, 340),
      _ => 174,
    },
    unit: switch (metric.unit) {
      'bytes' => 'By',
      'bytes_per_second' => 'By/s',
      'seconds' => 's',
      'per_second' => '/s',
      'ratio' => '%',
      _ => null,
    },
    series: ratio
        ? [
            for (final series in metric.series)
              DashboardSeries(
                unitIoUuid: series.unitIoUuid,
                name: series.name,
                points: [
                  for (final point in series.points)
                    if (point.value case final num value)
                      DashboardPoint(time: point.time, value: value * 100),
                ],
              ),
          ]
        : metric.series,
  );
}

const _titlesRu = {
  'http_requests_total': 'HTTP-запросы',
  'http_requests_status': 'HTTP-запросы по статусу',
  'http_mean_duration': 'Средняя длительность HTTP-запроса',
  'http_p50': 'Медиана длительности HTTP-запроса',
  'http_under_100ms': 'HTTP-запросы быстрее 100 мс',
  'http_p90': 'Длительность HTTP-запросов · p90',
  'mqtt_messages': 'Входящие MQTT-сообщения',
  'mqtt_forwards': 'Пересылки MQTT-сообщений',
  'mqtt_forward_percentiles': 'Длительность пересылки MQTT · перцентили',
  'mqtt_mean_duration': 'Средняя длительность обработки MQTT',
  'docker_cpu': 'Общая загрузка CPU',
  'docker_memory': 'Общая занятая память',
  'docker_network': 'Общий сетевой трафик',
  'docker_disk': 'Ввод-вывод диска',
  'docker_memory_heatmap': 'Память по контейнерам',
  'docker_network_rx': 'Входящий трафик по контейнерам',
  'emqx_connections': 'Активные соединения',
  'emqx_topics': 'Активные топики',
  'emqx_subscriptions': 'Активные подписки',
  'emqx_sent_total': 'Отправлено сообщений',
  'emqx_received_total': 'Получено сообщений',
  'emqx_retained': 'Сохранённые сообщения',
  'emqx_dropped_total': 'Отброшено сообщений',
  'emqx_message_rate': 'Скорость приёма сообщений',
  'emqx_traffic': 'Сетевой трафик брокера',
};
