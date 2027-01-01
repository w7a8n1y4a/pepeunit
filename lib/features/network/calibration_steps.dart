import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/calibration.dart';
import '../../locale/languages.dart';
import '../billing/controls.dart';
import '../workspace/workspace_page.dart';
import 'calibration_group.dart';

class CalibrationSteps extends StatelessWidget {
  const CalibrationSteps({required this.run, super.key});

  final CalibrationRun run;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final ops = run.status == 'Success' ? run.ops : null;
    final limit = run.limitingStep;
    final confirmed = run.confirmedIndex;
    final result = [
      if (ops != null) ...[
        t(
          'Подтверждённая нагрузка · $ops оп/с',
          'Confirmed throughput · $ops ops/s',
        ),
        t('Устойчиво · ${ops ~/ 2} сообщ./с', 'Stable · ${ops ~/ 2} msg/s'),
      ],
      if (confirmed >= 0) ?run.steps[confirmed].brokerRate(language),
      if (limit != null) ...[
        run.status == 'Error'
            ? t(
                'Последний непройденный этап · ${limit.targetOps} оп/с',
                'Last failed stage · ${limit.targetOps} ops/s',
              )
            : t(
                'Ближайший непройденный этап · ${limit.targetOps} оп/с',
                'Lowest failed rate above Q · ${limit.targetOps} ops/s',
              ),
        t('Цель · ${limit.rate} сообщ./с', 'Target · ${limit.rate} msg/s'),
      ],
    ];
    final settings = [
      t(
        'Маршрутов UnitIO · ${run.routeCount}',
        'UnitIO routes · ${run.routeCount}',
      ),
      t('Этап · ${run.seconds} с', 'Stage duration · ${run.seconds} s'),
      t(
        'Порог ${calibrationPercent(run.resourceLimit)}',
        'Threshold ${calibrationPercent(run.resourceLimit)}',
      ),
      if (run.networkLimit case final speed?)
        "${t('Сеть', 'Network')} · ${calibrationSpeed(speed, language)}",
      if (run.routeCount > 1)
        t('Нагрузка по всем маршрутам', 'Rates cover all routes'),
    ];
    final broker = [
      if (run.mqttQueueLimit case final queue?)
        t('Лимит очереди EMQX · $queue', 'EMQX queue limit · $queue'),
      if (run.mqttRateLimit case final ceiling?)
        t('Тест до $ceiling сообщ./с', 'Test ceiling $ceiling msg/s'),
      if (run.mqttWindow case final window?)
        t(
          'Начальное окно · до $window сообщений',
          'Initial window · up to $window messages',
        ),
    ];
    return WorkspaceSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                t('Замер · ${run.timestamp} UTC', 'Run · ${run.timestamp} UTC'),
                style: workspaceTableTitle,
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
          if (run.status != 'Running')
            Text(run.explanationLines(language).join('\n')),
          BillingGrid(
            minWidth: 220,
            children: [
              if (result.isNotEmpty)
                CalibrationGroup(
                  title: t('Результат', 'Result'),
                  lines: result,
                ),
              CalibrationGroup(
                title: t('Условия', 'Settings'),
                lines: settings,
              ),
              if (broker.isNotEmpty)
                CalibrationGroup(title: 'EMQX', lines: broker),
            ],
          ),
          if (run.steps.isNotEmpty) ...[
            Text(
              t('Этапы калибровки', 'Calibration stages'),
              style: workspaceTableTitle,
            ),
            _StageTable(run: run),
          ],
        ],
      ),
    );
  }
}

class _StageTable extends StatelessWidget {
  const _StageTable({required this.run});
  final CalibrationRun run;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final confirmed = run.confirmedIndex;
    final limiting = run.limitingIndex;
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxWidth < 545 * workspaceLabelScale(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.only(right: 34, bottom: 8),
                child: Row(
                  spacing: 12,
                  children: [
                    for (final label in [
                      t('Сообщ./с', 'Msg/s'),
                      t('Цель, оп/с', 'Target ops/s'),
                      'CPU',
                      'RAM',
                      t('Сеть', 'Network'),
                      t('Этап', 'Stage'),
                    ])
                      Expanded(
                        child: Text(label, style: workspaceTableHeading),
                      ),
                  ],
                ),
              ),
            for (final (index, step) in run.steps.indexed) ...[
              const Divider(height: 1, color: workspaceBorder),
              _Stage(
                key: ValueKey((index, step.rate)),
                compact: compact,
                step: step,
                result: index == confirmed
                    ? t('Итог Q', 'Final Q')
                    : index == limiting && run.ops != null
                    ? t('Предел', 'Limit')
                    : null,
                openByDefault: index == limiting,
                limit: run.resourceLimit,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Stage extends StatefulWidget {
  const _Stage({
    required this.compact,
    required this.step,
    required this.result,
    required this.openByDefault,
    required this.limit,
    super.key,
  });

  final bool compact;
  final CalibrationStep step;
  final String? result;
  final bool openByDefault;
  final double limit;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  bool? _expanded;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final step = widget.step;
    final compact = widget.compact;
    final ok = step.reason == null;
    final open = _expanded ?? widget.openByDefault;
    final status = WorkspaceStatusText(
      label:
          widget.result ??
          (ok ? t('Пройден', 'Passed') : t('Не пройден', 'Failed')),
      tone: ok ? WorkspaceStatusTone.success : WorkspaceStatusTone.warning,
    );
    final metrics = [
      for (final (label, value) in [
        ('CPU', step.cpu),
        ('RAM', step.ram),
        (t('Сеть', 'Network'), step.network),
      ])
        Expanded(
          child: _Metric(
            label: label,
            value: value,
            limit: widget.limit,
            compact: compact,
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: open,
          button: true,
          child: InkWell(
            onTap: () => setState(() => _expanded = !open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                spacing: 12,
                children: [
                  if (compact)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 6,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 8,
                            children: [
                              Text(
                                t(
                                  '${step.rate} сообщ./с',
                                  '${step.rate} msg/s',
                                ),
                              ),
                              status,
                            ],
                          ),
                          Text(
                            t(
                              'Цель · ${step.targetOps} оп/с',
                              'Target · ${step.targetOps} ops/s',
                            ),
                          ),
                          Row(spacing: 8, children: metrics),
                        ],
                      ),
                    )
                  else ...[
                    Expanded(child: Text('${step.rate}')),
                    Expanded(child: Text('${step.targetOps}')),
                    ...metrics,
                    Expanded(child: status),
                  ],
                  Icon(open ? Icons.expand_less : Icons.expand_more, size: 22),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _StageDetails(step: step),
          ),
      ],
    );
  }
}

class _StageDetails extends StatelessWidget {
  const _StageDetails({required this.step});
  final CalibrationStep step;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final messages = [
      t(
        'План · ${step.expected} сообщений',
        'Expected · ${step.expected} messages',
      ),
      t('На выходе · ${step.processed}', 'UnitIO outputs · ${step.processed}'),
      t('На входе · ${step.delivered}', 'UnitIO inputs · ${step.delivered}'),
      t('Сохранено · ${step.stored}', 'Stored · ${step.stored}'),
    ];
    final broker = [
      if (step.mqttWindow case final window?)
        t(
          'Окно этапа · до $window сообщений в полёте',
          'Stage window · up to $window messages in flight',
        ),
      if (step.mqttSent case final n?)
        t('Подано в клиент MQTT · $n', 'Submitted to MQTT client · $n'),
      if (step.mqttReceived case final n?)
        t('Ответов MQTT · $n', 'MQTT replies · $n'),
      ?step.brokerRate(language),
      ?step.brokerDrops(language),
    ];
    final timings = [
      t('Время · ${step.durationMs} мс', 'Duration · ${step.durationMs} ms'),
      if (step.mqttElapsedMs case final elapsed?)
        t(
          'Подача и ответы MQTT · $elapsed мс',
          'MQTT submissions and replies · $elapsed ms',
        ),
      if (step.mqttMaxLagMs case final lag?)
        t('Отставание от графика · до $lag мс', 'Peak schedule lag · $lag ms'),
      if (step.dataPipeWaitMs case final wait?)
        t('Ожидание DataPipe · $wait мс', 'DataPipe wait · $wait ms'),
    ];
    final network = [
      if (step.speed case final speed?)
        "${t('Сеть', 'Network')} · ${calibrationSpeed(speed, language)}",
      if (step.routingSamples case final samples?)
        t('Замеров маршрутизации · $samples', 'Routing samples · $samples'),
      if (step.queueP95UpperMicros case final queue?)
        "${t('Очередь обработки', 'Processing queue')} · ${calibrationP95(queue, language)}",
      if (step.publishP95UpperMicros case final publish?)
        "${t('Публикация до ACK', 'Publish to ACK')} · ${calibrationP95(publish, language)}",
    ];
    return BillingGrid(
      minWidth: 290,
      children: [
        for (final (title, lines) in [
          (t('Обработка сообщений', 'Message processing'), messages),
          (t('Время и задержки', 'Timing and delays'), timings),
          if (broker.isNotEmpty) ('MQTT', broker),
          if (network.isNotEmpty)
            (t('Сеть и маршрутизация', 'Network and routing'), network),
        ])
          CalibrationGroup(title: title, lines: lines),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.limit,
    required this.compact,
  });
  final String label;
  final double? value;
  final double limit;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final n = value;
    final accent = n != null && n > limit
        ? WorkspaceStatusTone.warning.color
        : WorkspaceStatusTone.success.color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: [
        if (compact)
          Text(label, style: const TextStyle(color: workspaceSecondary)),
        Text(
          calibrationPercent(n, limit: limit),
          semanticsLabel: '$label ${calibrationPercent(n, limit: limit)}',
          style: TextStyle(color: n != null && n > limit ? accent : null),
        ),
        if (n != null)
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: (n / 100).clamp(0.0, 1.0),
              color: accent,
              backgroundColor: workspaceBorder,
              minHeight: 4,
            ),
          )
        else
          const SizedBox(height: 4),
      ],
    );
  }
}
