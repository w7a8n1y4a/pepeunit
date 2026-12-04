import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../instances/resources.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../../units/unit_read.dart';
import '../code/code_modal.dart';
import '../hex_page.dart';
import '../slanted_choices.dart';
import 'network_chrome.dart';

class InstanceResourcesPage extends StatefulWidget {
  const InstanceResourcesPage({super.key});

  @override
  State<InstanceResourcesPage> createState() => _InstanceResourcesPageState();
}

class _InstanceResourcesPageState extends State<InstanceResourcesPage> {
  var _hours = 1;
  final _busy = <String>{};
  List<InstanceResourceSample>? _samples;
  InstanceNetworkTraffic? _traffic;
  String? _targetUrl;
  var _generation = 0;
  String? _failure;
  var _open = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = AppScope.of(context).target;
    final url = target?.signedIn == true && target?.ownsInstance == true
        ? target!.url
        : null;
    if (url == _targetUrl) return;
    _targetUrl = url;
    final generation = ++_generation;
    _samples = null;
    _traffic = null;
    _busy.clear();
    _failure = null;
    _open = false;
    if (url == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _generation) return;
      unawaited(_readHistory());
      unawaited(_readTraffic());
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final owner = _targetUrl != null;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = cardBoard(
      owner ? const ['period', 'history', 'traffic', 'limits'] : const [],
      wide: wide,
    );
    final slots = [for (final slot in board) _slot(slot, language)];
    appendError(
      slots,
      message: owner
          ? _failure
          : localized(language, 'Нужна роль Owner', 'The Owner role is needed'),
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: (id) => _tap(id, language));
  }

  HexSlot _slot(BoardSlot slot, String language) {
    if (slot.id == 'back') return backSlot(language, q: slot.q, r: slot.r);
    final latest = _samples?.firstOrNull;
    final traffic = _traffic;
    final title = switch (slot.id) {
      'period' => localized(language, 'Интервал', 'Period'),
      'history' => localized(language, 'Нагрузка', 'Resource usage'),
      'traffic' => localized(language, 'Месячный трафик', 'Monthly traffic'),
      _ => localized(language, 'Лимиты', 'Limits'),
    };
    final center = switch (slot.id) {
      'history' =>
        latest == null
            ? (_samples == null ? '—' : _noMeasurements(language))
            : [
                'CPU ${_percent(latest.cpuPercent)} · RAM ${_percent(latest.ramPercent)}',
                '${localized(language, 'Сеть', 'Network')} ${_percent(latest.networkPercent)}',
                'PostgreSQL ${_percent(latest.postgresPercent)}',
                'ClickHouse ${_percent(latest.clickHousePercent)}',
              ].join('\n'),
      'traffic' =>
        traffic == null
            ? '—'
            : '${byteText(traffic.estimatedBytes, language)} / '
                  '${byteText(traffic.limitBytes, language)}\n${_percent(traffic.limitPercent)}',
      _ => null,
    };
    return HexSlot(
      id: slot.id,
      title: title,
      color: networkColor,
      q: slot.q,
      r: slot.r,
      footer: slot.id == 'history' && latest != null
          ? '${shortStamp(latest.created)} UTC'
          : null,
      icon: slot.id == 'limits' ? 'assets/icons/status/flag.svg' : null,
      center: center,
      body: slot.id == 'period' ? _periodChoices(language) : null,
      tappable: slot.id != 'period',
      busy: _busy.contains(slot.id),
    );
  }

  Widget _periodChoices(String language) => LayoutBuilder(
    builder: (context, constraints) {
      final side = constraints.maxWidth;
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: side * 0.15,
          vertical: side * 0.25,
        ),
        child: SlantedChoices(
          fontSize: cellFont(side),
          maxWidth: side * 0.7,
          alignment: Alignment.center,
          choices: [
            for (final hours in const [1, 6, 24])
              SlantedChoice(
                label: localized(language, '$hours ч', '$hours h'),
                selected: _hours == hours,
                onTap: () {
                  if (_hours == hours || _busy.contains('history')) return;
                  setState(() {
                    _hours = hours;
                    _samples = null;
                  });
                  unawaited(_readHistory());
                },
              ),
          ],
        ),
      );
    },
  );

  Future<void> _tap(String id, String language) async {
    switch (id) {
      case 'back':
        popOrHome(context);
      case 'error':
        setState(() => _open = true);
      case 'limits':
        context.push('/peers/tune/resource-limits');
      case 'history':
        if (!await _readHistory() || !mounted) return;
        final samples = _samples!;
        final network = localized(language, 'Сеть', 'Network');
        final rate = localized(language, 'Б/с', 'B/s');
        final stamp = localized(language, 'Время', 'Time');
        await showCodeText(
          context,
          title: localized(
            language,
            'История нагрузки',
            'Resource usage history',
          ),
          color: networkColor,
          text: samples.isEmpty
              ? _noMeasurements(language)
              : [
                  '$stamp UTC | CPU | RAM | $network | PostgreSQL | ClickHouse',
                  for (final sample in samples)
                    '${shortStamp(sample.created)} | ${_percent(sample.cpuPercent)} | '
                        '${_percent(sample.ramPercent)} | ${_percent(sample.networkPercent)} '
                        '(${sample.networkBytesPerSecondLimit} $rate) | '
                        '${_percent(sample.postgresPercent)} | ${_percent(sample.clickHousePercent)}',
                ].join('\n'),
        );
      case 'traffic':
        if (!await _readTraffic() || !mounted) return;
        final traffic = _traffic!;
        final sampled = '${traffic.sampledMinutes} / ${traffic.elapsedMinutes}';
        final bytes =
            '${byteText(traffic.estimatedBytes, language)} / '
            '${byteText(traffic.limitBytes, language)}';
        await showCodeText(
          context,
          title: localized(language, 'Месячный трафик', 'Monthly traffic'),
          color: networkColor,
          text: [
            '${shortStamp(traffic.periodStart)} — ${shortStamp(traffic.periodEnd)} UTC',
            localized(
              language,
              'Оценка / лимит  $bytes',
              'Estimate / limit  $bytes',
            ),
            _percent(traffic.limitPercent),
            localized(
              language,
              'Минут с замерами  $sampled',
              'Minutes sampled  $sampled',
            ),
          ].join('\n'),
        );
    }
  }

  Future<bool> _readHistory() => _fetch('history', () async {
    final end = DateTime.now().toUtc();
    final samples = await AppScope.of(context).instanceResources(
      start: end.subtract(Duration(hours: _hours)),
      end: end,
    );
    return [...samples]..sort((a, b) => b.created.compareTo(a.created));
  }, (samples) => _samples = samples);

  Future<bool> _readTraffic() => _fetch(
    'traffic',
    () => AppScope.of(context).instanceNetworkTraffic(),
    (traffic) => _traffic = traffic,
  );

  Future<bool> _fetch<T>(
    String id,
    Future<T> Function() read,
    void Function(T) apply,
  ) async {
    if (_targetUrl == null || _busy.contains(id)) return false;
    final generation = _generation;
    bool current() => mounted && generation == _generation;
    setState(() {
      _busy.add(id);
      _failure = null;
      _open = false;
    });
    try {
      final result = await read();
      if (!current()) return false;
      setState(() => apply(result));
      return true;
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
      return false;
    } finally {
      if (current()) setState(() => _busy.remove(id));
    }
  }
}

String _percent(num value) => '${value.toStringAsFixed(1)}%';

String _noMeasurements(String language) =>
    localized(language, 'Замеров пока нет', 'No measurements yet');
