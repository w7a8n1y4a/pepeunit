import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../billing/calibration.dart';
import '../../billing/settings.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../billing/controls.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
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
                BillingLine(
                  t(
                    'Действующее Q · операций UnitIO/с',
                    'Current Q · UnitIO operations/s',
                  ),
                  report.ops?.toString() ?? '—',
                ),
                BillingLine(
                  t('Последний успешный замер', 'Last successful run'),
                  report.calibratedAt == null
                      ? '—'
                      : billingDate(report.calibratedAt!),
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
                      description: t(
                        'Все аппараты будут приостановлены. Тест меняет нагрузку по этапам и ищет максимальный устойчивый темп с сохранёнными лимитами. Если Q снизится, все пользователи перейдут на оплату только бонусами. Запустить?',
                        'All user units will pause during the test. It varies the load to find the highest stable rate using saved limits. If Q drops, all users switch to bonus-only spending. Start calibration?',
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
                if (selected.steps.isNotEmpty)
                  CalibrationSteps(key: ValueKey(selected.id), run: selected),
              ],
            ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          [
            t(
              'Маршрутов UnitIO · ${run.routeCount}',
              'UnitIO routes · ${run.routeCount}',
            ),
            if (run.routeCount > 1)
              t('Нагрузка указана суммарно', 'Rates cover all routes'),
          ].join(' · '),
          style: const TextStyle(color: workspaceSecondary),
        ),
        if (ops != null) ...[
          WorkspaceStatusText(
            tone: WorkspaceStatusTone.success,
            label: t(
              'Устойчиво · ${ops ~/ 2} сообщений/с × 2 (вход и выход) = $ops операций/с',
              'Stable · ${ops ~/ 2} messages/s × 2 (input and output) = $ops operations/s',
            ),
          ),
          if (confirmed >= 0)
            if (run.steps[confirmed].brokerRate(language) case final rate?)
              Text(rate),
        ],
        if (failed)
          Text(
            t(
              'Ошибка замера. Значение Q не изменено.',
              'Test failed. Q was not changed.',
            ),
          ),
        if (limit != null)
          Text(
            [
              failed
                  ? t('Последний непройденный этап', 'Last failed stage')
                  : t(
                      'Ближайший непройденный этап',
                      'Lowest failed rate above Q',
                    ),
              t(
                'цель ${limit.rate} сообщений/с (${limit.targetOps} операций/с)',
                'target ${limit.rate} messages/s (${limit.targetOps} operations/s)',
              ),
            ].join(' · '),
          ),
        WorkspaceStatusText(
          live: true,
          label: run.explanation(language),
          tone: failed
              ? WorkspaceStatusTone.error
              : limit != null
              ? WorkspaceStatusTone.warning
              : run.status == 'Running'
              ? WorkspaceStatusTone.pending
              : WorkspaceStatusTone.success,
        ),
      ],
    );
  }
}
