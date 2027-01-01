import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../billing/calibration.dart';
import '../../billing/settings.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../billing/controls.dart';
import '../billing/metrics.dart';
import '../workspace/catalog_page.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'calibration_steps.dart';

class CalibrationCommand extends StatefulWidget {
  const CalibrationCommand({this.refreshRevision = 0, super.key});

  final int refreshRevision;

  @override
  State<CalibrationCommand> createState() => _CalibrationCommandState();
}

class _CalibrationCommandState extends State<CalibrationCommand> {
  Timer? _timer;
  CalibrationReport? _report;
  String? _selected;
  bool _expanded = false;
  bool _busy = false;
  bool _running = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _request();
    });
  }

  @override
  void didUpdateWidget(CalibrationCommand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshRevision != oldWidget.refreshRevision) _request();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _request({bool start = false}) async {
    if (_busy || start && _running) return;
    final model = AppScope.of(context);
    final target = model.target;
    if (target == null ||
        !target.managesPeers ||
        !target.signedIn ||
        !model.dataPipeEnabled ||
        start && !target.ownsInstance) {
      return;
    }
    final revision = widget.refreshRevision;
    final session = (target.url, target.userUuid, target.role);
    bool active() =>
        mounted &&
        model.signedIn &&
        model.dataPipeEnabled &&
        (model.target?.url, model.target?.userUuid, model.target?.role) ==
            session;
    _timer?.cancel();
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      if (start) {
        await model.startCalibration();
        if (!active()) return;
        setState(() {
          _running = true;
          _expanded = false;
          _selected = null;
        });
      }
      final report = await model.calibrationReport();
      if (!active() || revision != widget.refreshRevision) return;
      setState(() {
        _report = report;
        _running = report.running;
        if (!report.runs.any((run) => run.id == _selected)) _selected = null;
      });
      final settings = model.targetSettings;
      if (!_running && target.ownsInstance && settings != null) {
        if (settings['pu_billing_calibrated_ops_per_second'] != report.ops ||
            DateTime.tryParse('${settings[calibratedAt]}')?.toUtc() !=
                report.calibratedAt) {
          await model.loadSettings();
        }
      }
    } catch (error) {
      if (active()) {
        final failure = switch (error) {
          ApiException() || LocalFailure() => error,
          _ => const LocalFailure(
            'Не удалось получить результат. Обновите данные.',
            'Could not retrieve the result. Refresh the data.',
          ),
        };
        setState(() => _failure = '$failure');
      }
    } finally {
      if (active()) {
        setState(() => _busy = false);
        if (revision != widget.refreshRevision) {
          // A manual refresh during a poll needs just one fresh report.
          _request();
        } else if (_running) {
          _timer = Timer(const Duration(seconds: 3), _request);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final owner = model.target?.ownsInstance == true;
    final report = _report;
    final runs = report?.runs ?? const <CalibrationRun>[];
    final selected =
        runs.where((run) => run.id == _selected).firstOrNull ??
        runs.firstOrNull;
    final live = runs.where((run) => run.status == 'Running').firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (report != null)
          WorkspaceStatisticsStrip(
            id: 'calibration-current',
            tiles: [
              StatisticsTile(
                id: 'throughput',
                label: t('Q · операций UnitIO/с', 'Q · UnitIO operations/s'),
                color: bonusColor,
                value: report.ops?.toString() ?? '—',
              ),
              StatisticsTile(
                id: 'date',
                label: t('Последний успешный замер', 'Last successful run'),
                color: mainBalanceColor,
                value: report.calibratedAt == null
                    ? '—'
                    : billingDate(report.calibratedAt!),
              ),
            ],
          ),
        if (_busy && report == null) const LinearProgressIndicator(),
        if (_failure != null) BillingFeedback(failure: _failure),
        if (_running)
          WorkspaceStatusText(
            live: true,
            label: [
              t(
                'Идёт калибровка. Работа аппаратов приостановлена.',
                'Calibration in progress. Units are paused.',
              ),
              if (live != null) live.explanation(language),
            ].join(' '),
            tone: WorkspaceStatusTone.pending,
          )
        else if (report != null && runs.isEmpty)
          Text(
            report.ops == null
                ? t('Замеров пока нет.', 'No tests yet.')
                : t(
                    'Для этого Q нет данных по этапам.',
                    'No stages were recorded for this Q.',
                  ),
            style: const TextStyle(color: workspaceSecondary),
          ),
        if (selected != null && selected.status == 'Error')
          WorkspaceStatusText(
            label: t(
              'Ошибка замера. Значение Q не изменено.',
              'Test failed. Q was not changed.',
            ),
            tone: WorkspaceStatusTone.error,
          ),
        if (selected != null && selected.status == 'Error' && !_expanded)
          Text(selected.explanationLines(language).first),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (selected != null && runs.length > 1)
              SizedBox(
                width: 360 * workspaceLabelScale(context),
                child: WorkspaceSelect<String>(
                  key: const ValueKey('calibration-history'),
                  label: t('История замеров', 'Test history'),
                  value: selected.id,
                  options: [
                    for (final run in runs)
                      WorkspaceSelectOption(run.id, run.label(language)),
                  ],
                  onChanged: (id) => setState(
                    () => _selected = id == runs.first.id ? null : id,
                  ),
                ),
              ),
            if (selected != null)
              CatalogButton(
                key: const ValueKey('calibration-stages'),
                label: t('Отчёт', 'Report'),
                icon: _expanded ? Icons.expand_less : Icons.expand_more,
                selected: _expanded,
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
            if (owner && !_running)
              BillingConfirm(
                label: t('Запустить калибровку', 'Start calibration'),
                description: t(
                  'Все аппараты будут приостановлены на время теста. Если Q снизится, все пользователи перейдут на оплату только бонусами. Запустить калибровку?',
                  'All user units will pause during the test. If Q drops, all users switch to bonus-only spending. Start calibration?',
                ),
                danger: true,
                onConfirm: report == null || _busy || _failure != null
                    ? null
                    : () => _request(start: true),
              ),
          ],
        ),
        if (selected != null && _expanded)
          CalibrationSteps(key: ValueKey(selected.id), run: selected),
      ],
    );
  }
}
