import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../instances/dashboard.dart';
import '../../instances/instance.dart';
import '../../locale/languages.dart';
import '../dashboards/monitoring_panels.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

class PublicInstanceDashboardContent extends StatefulWidget {
  const PublicInstanceDashboardContent({required this.url, super.key});

  final String url;

  @override
  State<PublicInstanceDashboardContent> createState() =>
      _PublicInstanceDashboardContentState();
}

class _PublicInstanceDashboardContentState
    extends State<PublicInstanceDashboardContent> {
  Future<PublicInstanceDashboard>? _dashboard;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    return FutureBuilder(
      future: _dashboard ??= model.publicInstanceDashboard(widget.url),
      builder: (context, snapshot) {
        final dashboard = snapshot.data;
        if (snapshot.hasError) {
          return CatalogError(
            language: language,
            error: '${snapshot.error}',
            retry: () => setState(() => _dashboard = null),
          );
        }
        if (dashboard == null) {
          return const WorkspaceSurface(
            padding: EdgeInsets.all(16),
            child: LinearProgressIndicator(),
          );
        }
        return _Overview(dashboard: dashboard, language: language);
      },
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.dashboard, required this.language});

  final PublicInstanceDashboard dashboard;
  final String language;

  @override
  Widget build(BuildContext context) {
    final dashboard = this.dashboard;
    final time = dashboard.generatedAt;
    String t(String ru, String en) => localized(language, ru, en);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        MonitoringPanels(
          minWidth: 150,
          maxColumns: 3,
          panels: [
            for (final (id, name) in [
              ('user_count', t('Пользователи', 'Users')),
              ('unit_count', t('Аппараты', 'Devices')),
              ('repo_count', t('Репозитории', 'Repositories')),
            ])
              MonitoringPanel(
                title: name,
                language: language,
                type: 'stat',
                height: 36,
                series: [
                  if (dashboard.totals[id] case final count?)
                    _singleValue(id, name, count, time),
                ],
              ),
          ],
        ),
        MonitoringPanel(
          title: t('Нагрузка инстанса за 7 дней', 'Instance load over 7 days'),
          language: language,
          unit: '%',
          maximum: 100,
          series: [
            _timeseries(dashboard.instanceLoad, 'cpu_percent', 'CPU'),
            _timeseries(
              dashboard.instanceLoad,
              'ram_percent',
              t('Память', 'Memory'),
            ),
            _timeseries(
              dashboard.instanceLoad,
              'network_width_percent',
              t('Сеть', 'Network'),
            ),
          ],
        ),
        MonitoringPanels(
          panels: [
            MonitoringPanel(
              title: t(
                'Запросы аппаратов · по часам',
                'Device requests · hourly',
              ),
              language: language,
              series: [
                _timeseries(
                  dashboard.deviceActivity,
                  'requests',
                  t('Запросы', 'Requests'),
                ),
              ],
            ),
            MonitoringPanel(
              title: t(
                'Трафик аппаратов · по часам',
                'Device traffic · hourly',
              ),
              language: language,
              unit: 'By',
              series: [
                _timeseries(
                  dashboard.deviceActivity,
                  'bytes',
                  t('Трафик', 'Traffic'),
                ),
              ],
            ),
          ],
        ),
        MonitoringPanel(
          title: t('Инстансы по версиям', 'Instances by version'),
          language: language,
          type: 'category-bars',
          height: 27.0 * dashboard.versions.length.clamp(1, 6),
          series: [
            for (final entry in dashboard.versions.entries)
              _singleValue(entry.key, entry.key, entry.value, time),
          ],
        ),
        _NetworkTable(language: language, instances: dashboard.instances),
        Text(
          t(
            'Данные на ${monitoringTime(time)}',
            'Snapshot at ${monitoringTime(time)}',
          ),
          textAlign: TextAlign.end,
          style: const TextStyle(color: workspaceSecondary, fontSize: 12),
        ),
      ],
    );
  }
}

DashboardSeries _singleValue(
  String key,
  String name,
  num value,
  DateTime time,
) => DashboardSeries(
  unitIoUuid: key,
  name: name,
  points: [DashboardPoint(time: time, value: value)],
);

DashboardSeries _timeseries(
  List<Map<String, Object?>> rows,
  String key,
  String name,
) => DashboardSeries(
  unitIoUuid: key,
  name: name,
  points: [
    for (final row in rows)
      if (row[key] case final num value)
        DashboardPoint(
          time: DateTime.parse(row['timestamp'] as String),
          value: value,
        ),
  ],
);

class _NetworkTable extends StatefulWidget {
  const _NetworkTable({required this.language, required this.instances});

  final String language;
  final List<PublicDashboardPeer> instances;

  @override
  State<_NetworkTable> createState() => _NetworkTableState();
}

class _NetworkTableState extends State<_NetworkTable> {
  var _offset = 0;
  static const _pageSize = 8;

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    final instances = widget.instances;
    String t(String ru, String en) => localized(language, ru, en);
    return DetailSection(
      title: t('Сеть инстансов', 'Instance network'),
      child: instances.isEmpty
          ? Text(t('Нет данных об инстансах', 'No instance data'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: constraints.maxWidth,
                      ),
                      child: DataTable(
                        showCheckboxColumn: false,
                        columns: [
                          DataColumn(label: Text(t('Инстанс', 'Instance'))),
                          DataColumn(label: Text(t('Версия', 'Version'))),
                          DataColumn(
                            label: Text(t('Последний опрос', 'Last scrape')),
                          ),
                          DataColumn(
                            label: Text(t('Пользователи', 'Users')),
                            numeric: true,
                          ),
                          DataColumn(
                            label: Text(t('Аппараты', 'Devices')),
                            numeric: true,
                          ),
                        ],
                        rows: [
                          for (final peer
                              in instances.skip(_offset).take(_pageSize))
                            DataRow(
                              onSelectChanged: (_) => context.push(
                                Uri(
                                  path: '/peers/instance',
                                  queryParameters: {'url': peer.url},
                                ).toString(),
                              ),
                              cells: [
                                DataCell(Text(instanceHost(peer.url))),
                                DataCell(Text(peer.version ?? '—')),
                                DataCell(
                                  Text(
                                    peer.scrapedAt == null
                                        ? '—'
                                        : monitoringTime(peer.scrapedAt!),
                                  ),
                                ),
                                DataCell(Text(peer.users?.toString() ?? '—')),
                                DataCell(Text(peer.devices?.toString() ?? '—')),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (instances.length > _pageSize)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: CatalogPagination(
                      language: language,
                      offset: _offset,
                      limit: _pageSize,
                      count: instances.length,
                      onStep: (direction) =>
                          setState(() => _offset += direction * _pageSize),
                    ),
                  ),
              ],
            ),
    );
  }
}
