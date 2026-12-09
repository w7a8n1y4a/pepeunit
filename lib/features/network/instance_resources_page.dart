import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/resources.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../../units/unit_read.dart';
import '../account/error_reader.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'instance_operations.dart';

class InstanceResourcesContent extends StatefulWidget {
  const InstanceResourcesContent({required this.onLimits, super.key});

  final VoidCallback onLimits;

  @override
  State<InstanceResourcesContent> createState() =>
      _InstanceResourcesContentState();
}

class _InstanceResourcesContentState extends State<InstanceResourcesContent> {
  static const _pageSize = 12;

  var _hours = 1;
  var _page = 0;
  final _busy = <String>{};
  final _failures = <String, String>{};
  List<InstanceResourceSample>? _samples;
  InstanceNetworkTraffic? _traffic;
  (String, String?)? _session;
  var _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = AppScope.of(context).target;
    final session = target?.signedIn == true && target?.ownsInstance == true
        ? (target!.url, target.userUuid)
        : null;
    if (session == _session) return;
    _session = session;
    final generation = ++_generation;
    _samples = null;
    _traffic = null;
    _page = 0;
    _busy.clear();
    _failures.clear();
    if (session == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation) return;
      unawaited(_readHistory());
      unawaited(_readTraffic());
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    if (_session == null) return const SizedBox.shrink();
    final traffic = _traffic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        DetailSection(
          title: localized(language, 'Нагрузка инстанса', 'Instance load'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final hours in const [1, 6, 24])
                    ChoiceChip(
                      label: Text(localized(language, '$hours ч', '$hours h')),
                      selected: _hours == hours,
                      onSelected: _busy.contains('history')
                          ? null
                          : (selected) {
                              if (!selected) return;
                              setState(() {
                                _hours = hours;
                                _samples = null;
                              });
                              unawaited(_readHistory());
                            },
                    ),
                  InstanceAction(
                    hint: 'history',
                    label: localized(language, 'Обновить', 'Refresh'),
                    busy: _busy.contains('history'),
                    onPressed: _busy.contains('history') ? null : _readHistory,
                  ),
                  InstanceAction(
                    hint: 'limits',
                    label: localized(language, 'Лимиты', 'Limits'),
                    onPressed: widget.onLimits,
                  ),
                ],
              ),
              if (_failures['history'] case final failure?)
                _error(language, failure),
              if (_samples case final rows?)
                rows.isEmpty
                    ? Text(
                        localized(
                          language,
                          'Замеров пока нет',
                          'No measurements yet',
                        ),
                      )
                    : _history(language, rows),
            ],
          ),
        ),
        DetailSection(
          title: localized(language, 'Месячный трафик', 'Monthly traffic'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              if (_failures['traffic'] case final failure?)
                _error(language, failure),
              if (traffic != null) ...[
                Text(
                  '${shortStamp(traffic.periodStart)} — ${shortStamp(traffic.periodEnd)} UTC',
                  style: const TextStyle(color: workspaceSecondary),
                ),
                Text(
                  '${byteText(traffic.estimatedBytes, language)} / '
                  '${byteText(traffic.limitBytes, language)} · ${_percent(traffic.limitPercent)}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                LinearProgressIndicator(
                  value: (traffic.limitPercent / 100).clamp(0, 1).toDouble(),
                  color: traffic.limitPercent >= 90 ? errorColor : addColor,
                ),
                Text(
                  localized(
                    language,
                    'Минут с замерами: ${traffic.sampledMinutes} из ${traffic.elapsedMinutes}',
                    'Minutes sampled: ${traffic.sampledMinutes} of ${traffic.elapsedMinutes}',
                  ),
                ),
              ],
              InstanceAction(
                hint: 'traffic',
                label: localized(
                  language,
                  'Обновить трафик',
                  'Refresh traffic',
                ),
                busy: _busy.contains('traffic'),
                onPressed: _busy.contains('traffic') ? null : _readTraffic,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _history(String language, List<InstanceResourceSample> rows) {
    final offset = _page * _pageSize;
    final end = (offset + _pageSize).clamp(0, rows.length);
    final headers = [
      localized(language, 'Время UTC', 'Time UTC'),
      'CPU',
      'RAM',
      localized(language, 'Сеть', 'Network'),
      'PostgreSQL',
      'ClickHouse',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${offset + 1}–$end ${localized(language, 'из', 'of')} ${rows.length}',
              style: const TextStyle(color: workspaceSecondary),
            ),
            IconButton(
              tooltip: localized(
                language,
                'Предыдущие замеры',
                'Previous measurements',
              ),
              onPressed: _page > 0 ? () => setState(() => _page--) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: localized(
                language,
                'Следующие замеры',
                'Next measurements',
              ),
              onPressed: end < rows.length
                  ? () => setState(() => _page++)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            horizontalMargin: 8,
            columnSpacing: 20,
            dataRowMinHeight: 34,
            dataRowMaxHeight: 48,
            columns: [
              for (final title in headers) DataColumn(label: Text(title)),
            ],
            rows: [
              for (final row in rows.getRange(offset, end))
                DataRow(
                  cells: [
                    DataCell(Text(shortStamp(row.created))),
                    DataCell(Text(_percent(row.cpuPercent))),
                    DataCell(Text(_percent(row.ramPercent))),
                    DataCell(
                      Tooltip(
                        message:
                            '${row.networkBytesPerSecondLimit} ${localized(language, 'Б/с', 'B/s')}',
                        child: Text(_percent(row.networkPercent)),
                      ),
                    ),
                    DataCell(Text(_percent(row.postgresPercent))),
                    DataCell(Text(_percent(row.clickHousePercent))),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _error(String language, String failure) => ErrorCell(
    message: describeFailure(failure, language),
    detail: LocalFailure.read(failure) == null ? failure : null,
    copyLabel: localized(language, 'Скопировать', 'Copy'),
  );

  Future<void> _readHistory() => _fetch(
    'history',
    () async {
      final end = DateTime.now().toUtc();
      final samples = await AppScope.of(context).instanceResources(
        start: end.subtract(Duration(hours: _hours)),
        end: end,
      );
      return [...samples]..sort((a, b) => b.created.compareTo(a.created));
    },
    (samples) {
      _samples = samples;
      _page = 0;
    },
  );

  Future<void> _readTraffic() => _fetch(
    'traffic',
    () => AppScope.of(context).instanceNetworkTraffic(),
    (traffic) => _traffic = traffic,
  );

  Future<void> _fetch<T>(
    String id,
    Future<T> Function() read,
    void Function(T) apply,
  ) async {
    if (_session == null || _busy.contains(id)) return;
    final generation = _generation;
    bool current() => mounted && generation == _generation;
    setState(() {
      _busy.add(id);
      _failures.remove(id);
    });
    try {
      final result = await read();
      if (current()) setState(() => apply(result));
    } catch (error) {
      if (current()) setState(() => _failures[id] = '$error');
    } finally {
      if (current()) setState(() => _busy.remove(id));
    }
  }
}

String _percent(num value) => '${value.toStringAsFixed(1)}%';
