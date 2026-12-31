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
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'calibration_group.dart';
import 'calibration_steps.dart';

class CalibrationCommand extends StatefulWidget {
  const CalibrationCommand({super.key});

  @override
  State<CalibrationCommand> createState() => _CalibrationCommandState();
}

class _CalibrationCommandState extends State<CalibrationCommand> {
  Timer? _timer;
  CalibrationReport? _report;
  String? _selected;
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
          _selected = null;
        });
      }
      final report = await model.calibrationReport();
      if (!active()) return;
      setState(() {
        _report = report;
        _running = report.running;
        if (!report.runs.any((run) => run.id == _selected)) _selected = null;
      });
      final settings = model.targetSettings;
      if (_running) {
        _timer = Timer(const Duration(seconds: 3), _request);
      } else if (target.ownsInstance && settings != null) {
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
      if (active()) setState(() => _busy = false);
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        DetailSection(
          title: t('Калибровка производительности', 'Performance calibration'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (report != null) ...[
                BillingGrid(
                  minWidth: 235,
                  children: [
                    BillingMetric(
                      label: t(
                        'Действующее Q · операций UnitIO/с',
                        'Current Q · UnitIO operations/s',
                      ),
                      icon: Icons.speed_outlined,
                      color: bonusColor,
                      value: report.ops?.toString() ?? '—',
                    ),
                    BillingMetric(
                      label: t(
                        'Последний успешный замер',
                        'Last successful run',
                      ),
                      icon: Icons.history,
                      color: mainBalanceColor,
                      value: report.calibratedAt == null
                          ? '—'
                          : billingDate(report.calibratedAt!),
                    ),
                  ],
                ),
                Text(
                  t(
                    'Калибровка определяет максимальную устойчивую нагрузку при сохранённых лимитах. Каждое сообщение даёт две операции UnitIO на входе и выходе.',
                    'Calibration finds the highest stable rate under the saved limits. Each message counts as two UnitIO operations, one input and one output.',
                  ),
                  style: const TextStyle(color: workspaceSecondary),
                ),
              ],
              if (_failure != null)
                BillingFeedback(failure: _failure)
              else if (_running)
                WorkspaceStatusText(
                  live: true,
                  label: t(
                    'Идёт калибровка. Работа аппаратов приостановлена.',
                    'Calibration in progress. Units are paused.',
                  ),
                  tone: WorkspaceStatusTone.pending,
                )
              else if (report != null && runs.isEmpty)
                Text(
                  report.ops == null
                      ? t('Замеров пока нет.', 'No tests yet.')
                      : t(
                          'Для этого Q этапы не записывались. Подробности появятся после нового замера.',
                          'No stages were recorded for this Q. Run another test to get details.',
                        ),
                ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (owner)
                    BillingConfirm(
                      label: t('Запустить калибровку', 'Start calibration'),
                      icon: Icons.play_arrow_outlined,
                      description: t(
                        'Все аппараты будут приостановлены на время теста.\nЕсли Q снизится, все пользователи перейдут на оплату только бонусами.\nЗапустить калибровку?',
                        'All user units will pause during the test.\nIf Q drops, all users switch to bonus-only spending.\nStart calibration?',
                      ),
                      danger: true,
                      onConfirm:
                          report == null ||
                              _running ||
                              _busy ||
                              _failure != null
                          ? null
                          : () => _request(start: true),
                    ),
                  CatalogButton(
                    label: t('Обновить данные', 'Refresh data'),
                    icon: Icons.refresh,
                    busy: _busy && !_running,
                    onPressed: _busy ? null : _request,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (selected != null)
          DetailSection(
            title: t('Отчёт о нагрузке', 'Load report'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (runs.length > 1)
                  WorkspaceSelect<String>(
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
                  )
                else
                  Text(selected.label(language), style: workspaceTableTitle),
                _Result(run: selected),
              ],
            ),
          ),
        if (selected != null && selected.steps.isNotEmpty)
          DetailSection(
            title: t('Этапы калибровки', 'Calibration stages'),
            child: CalibrationSteps(key: ValueKey(selected.id), run: selected),
          ),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.run});
  final CalibrationRun run;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final failed = run.status == 'Error';
    final limit = run.limitingStep;
    final ops = run.status == 'Success' ? run.ops : null;
    final confirmed = run.confirmedIndex;
    final reasons = run.explanationLines(language);
    final running = run.status == 'Running';
    final accent = failed
        ? WorkspaceStatusTone.error.color
        : limit != null || running
        ? spendingColor
        : availableColor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            Text(
              t(
                'Маршрутов UnitIO · ${run.routeCount}',
                'UnitIO routes · ${run.routeCount}',
              ),
              style: const TextStyle(color: workspaceSecondary),
            ),
            if (run.routeCount > 1)
              Text(
                t('Нагрузка указана суммарно', 'Rates cover all routes'),
                style: const TextStyle(color: workspaceSecondary),
              ),
            if (run.finished case final finished?)
              Text(
                t(
                  'Длительность · ${finished.difference(run.started).inSeconds} с',
                  'Duration · ${finished.difference(run.started).inSeconds} s',
                ),
                style: const TextStyle(color: workspaceSecondary),
              ),
          ],
        ),
        BillingGrid(
          minWidth: 290,
          children: [
            if (ops != null)
              CalibrationGroup(
                title: t('Подтверждённая нагрузка', 'Confirmed throughput'),
                icon: Icons.check_circle_outline,
                color: availableColor,
                children: [
                  Text(
                    t(
                      'Устойчиво · ${ops ~/ 2} сообщений/с × 2 (вход и выход) = $ops операций/с',
                      'Stable · ${ops ~/ 2} messages/s × 2 (input and output) = $ops operations/s',
                    ),
                  ),
                  if (confirmed >= 0)
                    if (run.steps[confirmed].brokerRate(language)
                        case final rate?)
                      Text(
                        rate,
                        style: const TextStyle(color: workspaceSecondary),
                      ),
                ],
              ),
            CalibrationGroup(
              title: limit != null
                  ? failed
                        ? t('Последний непройденный этап', 'Last failed stage')
                        : t(
                            'Ближайший непройденный этап',
                            'Lowest failed rate above Q',
                          )
                  : running
                  ? t('Ход замера', 'Test progress')
                  : t('Причина остановки', 'Stop reason'),
              color: accent,
              icon: running
                  ? Icons.timelapse
                  : failed || limit != null
                  ? Icons.warning_amber_outlined
                  : Icons.flag_outlined,
              children: [
                if (failed)
                  Text(
                    t(
                      'Ошибка замера. Значение Q не изменено.',
                      'Test failed. Q was not changed.',
                    ),
                  ),
                if (limit != null)
                  Text(
                    t(
                      'Цель · ${limit.rate} сообщений/с (${limit.targetOps} операций/с)',
                      'Target · ${limit.rate} messages/s (${limit.targetOps} operations/s)',
                    ),
                  ),
                Semantics(
                  liveRegion: true,
                  child: Text(reasons.first, style: TextStyle(color: accent)),
                ),
                for (final reason in reasons.skip(1))
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Text('•', style: TextStyle(color: accent)),
                      Expanded(child: Text(reason)),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
