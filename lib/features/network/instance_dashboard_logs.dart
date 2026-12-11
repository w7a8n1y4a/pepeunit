import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../instances/dashboard.dart';
import '../../locale/languages.dart';
import '../code/code_modal.dart';
import '../dashboards/panel_visualization.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

class InstanceDashboardLogContent extends StatefulWidget {
  const InstanceDashboardLogContent({required this.window, super.key});

  final String window;

  @override
  State<InstanceDashboardLogContent> createState() =>
      _InstanceDashboardLogContentState();
}

class _InstanceDashboardLogContentState
    extends State<InstanceDashboardLogContent> {
  final _search = TextEditingController();
  var _query = '';
  var _source = 'backend';
  var _filter = '';
  Future<InstanceDashboardLogs>? _logs;

  @override
  void didUpdateWidget(InstanceDashboardLogContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.window != widget.window) _logs = null;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _submit() => setState(() {
    _query = _search.text.trim();
    _logs = null;
  });

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    return DetailSection(
      title: t('Журналы инстанса', 'Instance logs'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final source in const ['backend', 'docker'])
                CatalogButton(
                  label: source == 'backend' ? 'Backend' : 'Docker',
                  hint: 'dashboard-logs-source',
                  selected: _source == source,
                  onPressed: () => setState(() {
                    _source = source;
                    _filter = '';
                    _logs = null;
                  }),
                ),
              if (_source == 'backend')
                DropdownButton<String>(
                  value: _filter,
                  onChanged: (value) => setState(() {
                    _filter = value ?? '';
                    _logs = null;
                  }),
                  items: [
                    for (final (id, label) in [
                      ('', t('Все уровни', 'All levels')),
                      ('debug', t('Отладка', 'Debug')),
                      ('info', t('Инфо', 'Info')),
                      ('warning', t('Предупреждения', 'Warnings')),
                      ('error', t('Ошибки', 'Errors')),
                      ('critical', t('Критические', 'Critical')),
                    ])
                      DropdownMenuItem(value: id, child: Text(label)),
                  ],
                ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  maxLength: 200,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: t(
                      'Поиск по тексту журнала',
                      'Search log messages',
                    ),
                    counterText: '',
                  ),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _submit(),
                ),
              ),
              CatalogButton(
                label: t('Найти', 'Search'),
                hint: 'dashboard-logs-search',
                icon: Icons.search,
                onPressed: _submit,
              ),
            ],
          ),
          FutureBuilder(
            key: ValueKey((widget.window, _source, _query, _filter)),
            future: _logs ??= model.instanceDashboardLogs(
              window: widget.window,
              source: _source,
              search: _query,
              level: _filter.isEmpty ? null : _filter,
            ),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return CatalogError(
                  language: language,
                  error: '${snapshot.error}',
                  retry: _submit,
                );
              }
              final logs = snapshot.data;
              if (logs == null) return const LinearProgressIndicator();
              final aggregationUnavailable =
                  _source == 'backend' && !logs.aggregationAvailable;
              if (logs.entries.isEmpty &&
                  logs.groups.isEmpty &&
                  !aggregationUnavailable) {
                return Text(t('Нет записей по запросу', 'No matching logs'));
              }
              return _LogResults(
                logs: logs,
                language: language,
                aggregationUnavailable: aggregationUnavailable,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LogResults extends StatelessWidget {
  const _LogResults({
    required this.logs,
    required this.language,
    required this.aggregationUnavailable,
  });

  final InstanceDashboardLogs logs;
  final String language;
  final bool aggregationUnavailable;

  @override
  Widget build(BuildContext context) {
    String t(String ru, String en) => localized(language, ru, en);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (aggregationUnavailable)
          Text(
            t('Сводка журнала недоступна', 'Log aggregation is unavailable'),
            style: const TextStyle(color: workspaceSecondary),
          ),
        if (logs.truncated)
          Text(
            t(
              'Показаны только последние совпадения. Сузьте период поиска.',
              'Showing recent matches. Shorten the search range for more detail.',
            ),
            style: const TextStyle(color: workspaceSecondary),
          ),
        if (logs.groups.isNotEmpty)
          ExpansionTile(
            title: Text(t('Сгруппированные сообщения', 'Grouped messages')),
            initiallyExpanded: true,
            children: [
              for (final group in logs.groups.take(10))
                ListTile(
                  title: Text(
                    group.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text([?group.level, ?group.logger].join(' · ')),
                  trailing: Text('×${group.count}'),
                  onTap: () => showCodeText(
                    context,
                    title: t('Группа сообщений', 'Log group'),
                    color: workspaceSecondary,
                    text: [group.message, ?group.traceback].join('\n\n'),
                  ),
                ),
              if (logs.groups.length > 10)
                Text(
                  t('Показаны первые 10 групп', 'Showing the first 10 groups'),
                ),
            ],
          ),
        if (logs.entries.isNotEmpty)
          SizedBox(
            height: 340,
            child: PanelVisualization(
              type: 'logs',
              language: language,
              series: [
                DashboardSeries(
                  unitIoUuid: 'instance-logs',
                  name: t('Журналы', 'Logs'),
                  points: [
                    for (final entry in logs.entries)
                      DashboardPoint(
                        time: entry.timestamp,
                        value: {
                          'level': entry.level ?? '',
                          'text': [
                            if (entry.container.isNotEmpty)
                              '[${entry.container}]',
                            entry.message,
                          ].join(' '),
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
