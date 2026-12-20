import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_values.dart';
import '../../instances/dashboard.dart';
import '../../locale/languages.dart';
import '../dashboards/dashboards_chrome.dart';
import '../dashboards/monitoring_panels.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'instance_dashboard_logs.dart';
import 'instance_resources_page.dart';

class InstanceDashboardContent extends StatefulWidget {
  const InstanceDashboardContent({
    required this.owner,
    required this.onLimits,
    required this.scrollController,
    this.scrollHeader,
    this.scrollPadding = EdgeInsets.zero,
    this.showLimits = false,
    super.key,
  });

  final bool owner;
  final bool showLimits;
  final VoidCallback onLimits;
  final ScrollController scrollController;
  final Widget? scrollHeader;
  final EdgeInsetsGeometry scrollPadding;

  @override
  State<InstanceDashboardContent> createState() =>
      _InstanceDashboardContentState();
}

enum _Tab {
  backend,
  docker,
  emqx,
  logs,
  limits;

  bool get showsMetrics => this == backend || this == docker || this == emqx;
}

class _InstanceDashboardContentState extends State<InstanceDashboardContent> {
  static const _windows = {
    300: '5m',
    1200: '20m',
    3600: '1h',
    21600: '6h',
    86400: '24h',
    604800: '7d',
  };

  late var _tab = widget.showLimits ? _Tab.limits : _Tab.backend;
  var _range = 3600;
  var _refreshSeconds = 5;
  final _refreshRevision = ValueNotifier(0);
  final _chartStorage = PageStorageBucket();
  Timer? _timer;
  Future<InstanceDashboard>? _metrics;
  Completer<void>? _metricsAbort;
  InstanceDashboardResponseCache? _responseCache;
  (InstanceDashboard, String, _Tab)? _displayedKey;
  Widget? _displayedMetrics;
  var _loading = false;

  String get _window => _windows[_range]!;

  @override
  void initState() {
    super.initState();
    _scheduleRefresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _metricsAbort?.complete();
    _refreshRevision.dispose();
    super.dispose();
  }

  void _scheduleRefresh() {
    _timer?.cancel();
    _timer = _refreshSeconds == 0 || _tab == _Tab.limits
        ? null
        : Timer.periodic(Duration(seconds: _refreshSeconds), (_) => _refresh());
  }

  void _select(_Tab tab) {
    if (tab == _tab) return;
    if (widget.scrollController.hasClients) widget.scrollController.jumpTo(0);
    setState(() {
      _tab = tab;
      _resetMetrics();
    });
    _scheduleRefresh();
  }

  void _changeRange(int range) {
    if (range == _range) return;
    setState(() {
      _range = range;
      _resetMetrics();
    });
    _scheduleRefresh();
  }

  void _resetMetrics() {
    _metricsAbort?.complete();
    _metricsAbort = null;
    _responseCache = null;
    _metrics = null;
    _displayedKey = null;
    _displayedMetrics = null;
  }

  void _changeInterval(int interval) {
    if (interval == _refreshSeconds) return;
    setState(() => _refreshSeconds = interval);
    _scheduleRefresh();
  }

  void _refresh() {
    if (_tab == _Tab.logs) {
      _refreshRevision.value++;
    } else if (_tab.showsMetrics && !_loading) {
      _metrics = null;
      _refreshRevision.value++;
    }
  }

  Future<InstanceDashboard> _readMetrics(AppModel model) {
    final window = _window;
    final group = _tab.name;
    final abort = _metricsAbort = Completer<void>();
    final cache = _tab == _Tab.backend
        ? _responseCache ??= InstanceDashboardResponseCache()
        : null;
    _loading = true;
    final request = Future<InstanceDashboard>.sync(
      () => model.instanceDashboard(
        window,
        group: group,
        abortTrigger: abort.future,
        responseCache: cache,
      ),
    );
    void markComplete() {
      if (identical(_metricsAbort, abort)) _metricsAbort = null;
      if (identical(_metrics, request)) _loading = false;
    }

    unawaited(
      request.then<void>(
        (_) => markComplete(),
        onError: (Object error, StackTrace _) {
          if (error is TimeoutException && !abort.isCompleted) abort.complete();
          markComplete();
        },
      ),
    );
    return request;
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final tab = _tab;
    final header = widget.scrollHeader;
    String t(String ru, String en) => localized(language, ru, en);
    final tabButtons = [
      for (final (item, label, icon) in [
        (_Tab.backend, 'Backend', Icons.monitor_heart_outlined),
        (_Tab.docker, 'Docker', Icons.view_in_ar_outlined),
        (_Tab.emqx, 'EMQX', Icons.hub_outlined),
        if (widget.owner) ...[
          (_Tab.logs, t('Журналы', 'Logs'), Icons.receipt_long_outlined),
          (_Tab.limits, t('Лимиты', 'Limits'), Icons.speed),
        ],
      ])
        CatalogButton(
          label: label,
          icon: header == null ? icon : null,
          padding: header == null
              ? null
              : const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          hint: 'dashboard-${item.name}',
          selected: tab == item,
          onPressed: () => _select(item),
        ),
    ];
    final tabs = header == null
        ? Wrap(spacing: 8, runSpacing: 8, children: tabButtons)
        : SingleChildScrollView(
            primary: false,
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 4, children: tabButtons),
          );
    final timing = DashboardTimingControls(
      language: language,
      range: _range,
      refreshSeconds: _refreshSeconds,
      onRange: _changeRange,
      onInterval: _changeInterval,
      onRefresh: () {
        _refresh();
        _scheduleRefresh();
      },
      tight: header != null,
      iconOnlyRefresh: true,
      periods: _windows.keys.toList(growable: false),
      spread: header != null,
      refreshHint: 'dashboard-refresh',
    );
    final toolbar = WorkspaceSurface(
      key: const ValueKey('instance-monitoring-toolbar'),
      padding: const EdgeInsets.all(8),
      child: tab == _Tab.limits
          ? tabs
          : LayoutBuilder(
              builder: (context, constraints) {
                final minimum = MediaQuery.textScalerOf(context)
                    .scale(widget.owner ? 700 : 500);
                if (header == null && constraints.maxWidth >= minimum) {
                  return Row(
                    spacing: 12,
                    children: [
                      Expanded(child: tabs),
                      timing,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    tabs,
                    if (header != null)
                      timing
                    else
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: timing,
                      ),
                  ],
                );
              },
            ),
    );

    final content = RepaintBoundary(
      child: ValueListenableBuilder(
        valueListenable: _refreshRevision,
        child: header == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [header, toolbar, const SizedBox(height: 12)],
              ),
        builder: (context, revision, scrollHeader) =>
            widget.owner && tab == _Tab.logs
            ? InstanceDashboardLogContent(
                window: _window,
                refreshRevision: revision,
                scrollController: widget.scrollController,
                scrollHeader: scrollHeader,
                scrollPadding: widget.scrollPadding,
              )
            : _buildMetricsView(model, language, tab, scrollHeader),
      ),
    );
    if (header != null) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        toolbar,
        Expanded(child: content),
      ],
    );
  }

  Widget _buildMetricsView(
    AppModel model,
    String language,
    _Tab tab,
    Widget? scrollHeader,
  ) {
    final Widget content;
    if (tab.showsMetrics) {
      content = FutureBuilder(
        key: ValueKey((_window, tab)),
        future: _metrics ??= _readMetrics(model),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            _displayedKey = null;
            _displayedMetrics = null;
            return SliverToBoxAdapter(
              child: CatalogError(
                language: language,
                error: snapshot.error.toString(),
                retry: _refresh,
              ),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const SliverToBoxAdapter(
              child: LinearProgressIndicator(color: workspaceSecondary),
            );
          }
          final key = (data, language, tab);
          if (key == _displayedKey) return _displayedMetrics!;
          _displayedKey = key;
          return _displayedMetrics = _metricsFor(data, language, tab);
        },
      );
    } else {
      content = SliverToBoxAdapter(
        child: InstanceResourcesContent(onLimits: widget.onLimits),
      );
    }
    return PageStorage(
      bucket: _chartStorage,
      child: CustomScrollView(
        key: const ValueKey('instance-dashboard-scroll'),
        controller: widget.scrollController,
        slivers: [
          if (scrollHeader == null)
            content
          else
            SliverPadding(
              padding: widget.scrollPadding,
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(child: scrollHeader),
                  content,
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _metricsFor(InstanceDashboard data, String language, _Tab tab) {
    if (!data.prometheus) {
      return SliverToBoxAdapter(
        child: WorkspaceStatusText(
          label: localized(
            language,
            'Prometheus недоступен',
            'Prometheus is unavailable',
          ),
          tone: WorkspaceStatusTone.neutral,
        ),
      );
    }
    final metrics = {
      for (final metric in data.metrics)
        if (metric.group == tab.name) metric.id: metric,
    };
    if (metrics.isEmpty) {
      return SliverToBoxAdapter(
        child: WorkspaceStatusText(
          label: localized(
            language,
            'Нет метрик за период',
            'No metrics in this range',
          ),
          tone: WorkspaceStatusTone.neutral,
        ),
      );
    }
    return _MetricsContent(tab: tab, metrics: metrics, language: language);
  }
}

class _MetricsContent extends StatelessWidget {
  const _MetricsContent({
    required this.tab,
    required this.metrics,
    required this.language,
  });

  final _Tab tab;
  final Map<String, InstanceDashboardMetric> metrics;
  final String language;

  @override
  Widget build(BuildContext context) {
    final panels = switch (tab) {
      _Tab.backend => _charts(_backendCharts, statisticsTable: true),
      _Tab.docker => [
        () => _tiles(_dockerStats, height: 106),
        () => _tiles(_diskStats, height: 84),
        ..._charts(_dockerCharts),
      ],
      _Tab.emqx => [
        () => _tiles(_emqxActivity, singleRow: true),
        () => _tiles(_emqxMessages, singleRow: true),
        ..._charts(const ['emqx_message_rate']),
      ],
      _ => const [],
    };
    return SliverList.separated(
      itemCount: panels.length,
      itemBuilder: (context, index) => panels[index](),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
    );
  }

  List<Widget Function()> _charts(
    List<String> ids, {
    bool statisticsTable = false,
  }) => [
    for (final id in ids)
      if (metrics[id] case final metric?)
        () => _metric(metric, language, statisticsTable: statisticsTable),
  ];

  Widget _tiles(
    Map<String, Color> colors, {
    double height = 94,
    bool singleRow = false,
  }) {
    final panels = [
      for (final MapEntry(key: id, value: color) in colors.entries)
        if (metrics[id] case final metric?)
          _MetricTile(
            key: ValueKey(id),
            metric: metric,
            language: language,
            color: color,
            height: height,
            compactTitle: singleRow ? _shortEmqxTitle(id, language) : null,
          ),
    ];
    if (panels.isEmpty) return const SizedBox.shrink();
    if (singleRow) {
      return Row(
        spacing: 8,
        children: [for (final panel in panels) Expanded(child: panel)],
      );
    }
    return MonitoringPanels(
      panels: panels,
      maxColumns: colors.length,
      minWidth: colors.length >= 3 ? 96 : 110,
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.metric,
    required this.language,
    required this.color,
    required this.height,
    this.compactTitle,
    super.key,
  });

  final InstanceDashboardMetric metric;
  final String language;
  final Color color;
  final double height;
  final String? compactTitle;

  @override
  Widget build(BuildContext context) {
    final value = metric.available
        ? metric.series
              .expand((series) => series.points.reversed.take(1))
              .map((point) => point.value)
              .whereType<num>()
              .firstOrNull
        : null;
    final label = value == null
        ? '—'
        : dashboardNumberLabel(
            _scaled(metric, value),
            language: language,
            unit: _unit(metric),
            compact: true,
          );
    final title = _title(metric, language);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = compactTitle != null && constraints.maxWidth < 124;
        return WorkspaceSurface(
          color: color.withValues(alpha: .48),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 12,
            vertical: 9,
          ),
          child: SizedBox(
            height: compact ? height - 18 : height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Tooltip(
                  message: title,
                  child: compact
                      ? FittedBox(
                          alignment: AlignmentDirectional.centerStart,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            compactTitle!,
                            semanticsLabel: title,
                            style: const TextStyle(
                              color: workspaceSecondary,
                              fontSize: 14,
                            ),
                          ),
                        )
                      : Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: workspaceSecondary,
                            fontSize: 14,
                          ),
                        ),
                ),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.bottomStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 33,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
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

String? _shortEmqxTitle(String id, String language) => switch (id) {
  'emqx_connections' => localized(language, 'Соединения', 'Connections'),
  'emqx_topics' => localized(language, 'Топики', 'Topics'),
  'emqx_subscriptions' => localized(language, 'Подписки', 'Subscriptions'),
  'emqx_sent_total' => localized(language, 'Отправлено', 'Sent'),
  'emqx_received_total' => localized(language, 'Получено', 'Received'),
  'emqx_retained' => localized(language, 'Сохранено', 'Retained'),
  'emqx_dropped_total' => localized(language, 'Отброшено', 'Dropped'),
  _ => null,
};

String _title(InstanceDashboardMetric metric, String language) =>
    language == 'ru'
    ? _titlesRu[metric.id] ?? metric.title
    : _titlesEn[metric.id] ?? metric.title;

String? _unit(InstanceDashboardMetric metric) => switch (metric.unit) {
  'bytes' => 'By',
  'bytes_per_second' => 'By/s',
  'seconds' => 's',
  'per_second' => '/s',
  'ratio' => '%',
  _ => null,
};

num _scaled(InstanceDashboardMetric metric, num value) =>
    metric.unit == 'ratio' ? value * 100 : value;

Widget _metric(
  InstanceDashboardMetric metric,
  String language, {
  required bool statisticsTable,
}) {
  final heatmap = metric.kind == 'heatmap';
  return MonitoringPanel(
    key: ValueKey(metric.id),
    title: _title(metric, language),
    language: language,
    available: metric.available,
    statisticsTable: statisticsTable,
    type: heatmap ? 'series-heatmap' : 'timeseries',
    height: heatmap
        ? (metric.series.length * 22.0 + 26).clamp(135, 390)
        : (statisticsTable ? 290 : 245),
    unit: _unit(metric),
    series: metric.unit == 'ratio'
        ? [
            for (final series in metric.series)
              DashboardSeries(
                unitIoUuid: series.unitIoUuid,
                name: series.name,
                points: [
                  for (final point in series.points)
                    if (point.value case final num value)
                      DashboardPoint(
                        time: point.time,
                        value: _scaled(metric, value),
                      ),
                ],
              ),
          ]
        : metric.series,
  );
}

const _backendCharts = [
  'http_requests_total',
  'http_requests_status',
  'http_mean_duration',
  'http_p95',
  'mqtt_messages',
  'mqtt_forwards',
  'mqtt_forward_percentiles',
  'mqtt_mean_duration',
];

const _dockerCharts = [
  'docker_cpu_heatmap',
  'docker_memory_heatmap',
  'docker_network_heatmap',
  'docker_disk_heatmap',
];

const _blue = Color(0xFF89C9FF);
const _violet = Color(0xFFC5B3FF);
const _teal = Color(0xFF68DBC8);
const _green = Color(0xFF9ED493);
const _pink = Color(0xFFF4A5C3);
const _coral = Color(0xFFFF998F);
const _indigo = Color(0xFFA6B4FA);

const _dockerStats = {
  'docker_cpu': _blue,
  'docker_memory': _violet,
  'docker_network_received': _teal,
  'docker_network_sent': _green,
};

const _diskStats = {'docker_disk_read': _indigo, 'docker_disk_write': _pink};

const _emqxActivity = {
  'emqx_connections': _blue,
  'emqx_topics': _violet,
  'emqx_subscriptions': _teal,
};

const _emqxMessages = {
  'emqx_sent_total': _green,
  'emqx_received_total': _indigo,
  'emqx_retained': _pink,
  'emqx_dropped_total': _coral,
};

const _titlesRu = {
  'http_requests_total': 'HTTP-запросы в секунду',
  'http_requests_status': 'HTTP-запросы по статусу',
  'http_mean_duration': 'Среднее время ответа',
  'http_p95': 'Время ответа · P95',
  'mqtt_messages': 'Входящие и пересланные MQTT-сообщения',
  'mqtt_forwards': 'Пересылки MQTT-сообщений',
  'mqtt_forward_percentiles': 'Длительность пересылки MQTT · перцентили',
  'mqtt_mean_duration': 'Средняя длительность пересылки MQTT',
  'docker_cpu': 'Загрузка CPU',
  'docker_memory': 'Занятая RAM',
  'docker_network_received': 'Сеть · вход',
  'docker_network_sent': 'Сеть · выход',
  'docker_disk_read': 'Диск · чтение',
  'docker_disk_write': 'Диск · запись',
  'docker_cpu_heatmap': 'CPU по контейнерам',
  'docker_memory_heatmap': 'RAM по контейнерам',
  'docker_network_heatmap': 'Сетевой трафик по контейнерам',
  'docker_disk_heatmap': 'Дисковый I/O по контейнерам',
  'emqx_connections': 'Активные соединения',
  'emqx_topics': 'Активные топики',
  'emqx_subscriptions': 'Активные подписки',
  'emqx_sent_total': 'Отправлено сообщений',
  'emqx_received_total': 'Получено сообщений',
  'emqx_retained': 'Сохранённые сообщения',
  'emqx_dropped_total': 'Отброшено сообщений',
  'emqx_message_rate': 'Получено сообщений в секунду',
};

const _titlesEn = {
  'http_requests_total': 'HTTP requests per second',
  'http_mean_duration': 'Average response time',
  'http_p95': 'Response time · P95',
  'docker_cpu': 'CPU usage',
  'docker_memory': 'RAM used',
  'docker_network_received': 'Network in',
  'docker_network_sent': 'Network out',
  'docker_disk_read': 'Disk read',
  'docker_disk_write': 'Disk write',
  'emqx_connections': 'Active connections',
  'emqx_topics': 'Active topics',
  'emqx_subscriptions': 'Active subscriptions',
  'emqx_sent_total': 'Messages sent',
  'emqx_received_total': 'Messages received',
  'emqx_retained': 'Retained messages',
  'emqx_dropped_total': 'Dropped messages',
  'emqx_message_rate': 'Messages received per second',
};
