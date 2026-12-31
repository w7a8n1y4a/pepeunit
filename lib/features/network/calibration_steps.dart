import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/calibration.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

class CalibrationSteps extends StatelessWidget {
  const CalibrationSteps({required this.run, super.key});

  final CalibrationRun run;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final threshold = calibrationPercent(run.resourceLimit);
    final limit = run.networkLimit;
    final confirmed = run.confirmedIndex;
    final limiting = run.limitingIndex;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          [
            t('Этапы по ${run.seconds} с', '${run.seconds} s stages'),
            t('Порог $threshold', 'Threshold $threshold'),
            if (limit != null)
              t(
                'Канал ${calibrationSpeed(limit, language)}',
                'Bandwidth ${calibrationSpeed(limit, language)}',
              ),
            if (run.mqttQueueLimit case final queue?)
              t('Лимит очереди EMQX · $queue', 'EMQX queue limit · $queue'),
            if (run.mqttRateLimit case final ceiling?)
              t('Тест до $ceiling сообщ./с', 'Test ceiling $ceiling msg/s'),
            if (run.mqttWindow case final window?)
              t(
                'Начальное окно · до $window сообщений в полёте на всех маршрутах',
                'Initial window · up to $window messages in flight across all routes',
              ),
          ].join(' · '),
          style: const TextStyle(color: workspaceSecondary),
        ),
        LayoutBuilder(
          builder: (context, bounds) {
            final compact =
                bounds.maxWidth < 545 * workspaceLabelScale(context);
            return Column(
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
        ),
      ],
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
            child: Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                Text(
                  t(
                    'План · ${step.expected} сообщений',
                    'Expected · ${step.expected} messages',
                  ),
                  style: const TextStyle(color: workspaceSecondary),
                ),
                for (final (label, n) in [
                  if (step.mqttSent case final n?)
                    (t('Подано в клиент MQTT', 'Submitted to MQTT client'), n),
                  (t('На выходе', 'UnitIO outputs'), step.processed),
                  (t('На входе', 'UnitIO inputs'), step.delivered),
                  (t('Сохранено', 'Stored'), step.stored),
                ])
                  Text(
                    '$label · $n',
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                Text(
                  t(
                    'Время · ${step.durationMs} мс',
                    'Duration · ${step.durationMs} ms',
                  ),
                ),
                if (step.mqttWindow case final window?)
                  Text(
                    t(
                      'Окно этапа · до $window сообщений в полёте',
                      'Stage window · up to $window messages in flight',
                    ),
                  ),
                if (step.mqttReceived case final n?)
                  Text(t('Ответов MQTT · $n', 'MQTT replies · $n')),
                if (step.mqttElapsedMs case final elapsed?)
                  Text(
                    t(
                      'Подача и ответы MQTT · $elapsed мс',
                      'MQTT submissions and replies · $elapsed ms',
                    ),
                  ),
                if (step.brokerRate(language) case final rate?) Text(rate),
                if (step.brokerDrops(language) case final drops?) Text(drops),
                if (step.mqttMaxLagMs case final lag?)
                  Text(
                    t(
                      'Отставание от графика · до $lag мс',
                      'Peak schedule lag · $lag ms',
                    ),
                  ),
                if (step.routingSamples case final samples?)
                  Text(
                    t(
                      'Замеров маршрутизации · $samples',
                      'Routing samples · $samples',
                    ),
                  ),
                if (step.queueP95UpperMicros case final queue?)
                  Text(
                    "${t('Очередь обработки', 'Processing queue')} · ${calibrationP95(queue, language)}",
                  ),
                if (step.publishP95UpperMicros case final publish?)
                  Text(
                    "${t('Публикация до ACK', 'Publish to ACK')} · ${calibrationP95(publish, language)}",
                  ),
                if (step.dataPipeWaitMs case final wait?)
                  Text(
                    t(
                      'Ожидание DataPipe · $wait мс',
                      'DataPipe wait · $wait ms',
                    ),
                  ),
                if (step.speed case final speed?)
                  Text(
                    '${t('Сеть', 'Network')} · ${calibrationSpeed(speed, language)}',
                  ),
              ],
            ),
          ),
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
              minHeight: 3,
            ),
          )
        else
          const SizedBox(height: 3),
      ],
    );
  }
}
