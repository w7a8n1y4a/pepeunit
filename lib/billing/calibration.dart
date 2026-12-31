import '../locale/languages.dart';

typedef CalibrationReport = ({
  bool running,
  int? ops,
  DateTime? calibratedAt,
  List<CalibrationRun> runs,
});

typedef CalibrationRun = ({
  String id,
  DateTime started,
  DateTime? finished,
  String status,
  int? ops,
  String? reason,
  double resourceLimit,
  int? networkLimit,
  int seconds,
  int routeCount,
  int? mqttQueueLimit,
  int? mqttWindow,
  int? mqttRateLimit,
  List<CalibrationStep> steps,
});

typedef CalibrationStep = ({
  int rate,
  int expected,
  int processed,
  int delivered,
  int stored,
  int durationMs,
  int? mqttWindow,
  int? mqttSent,
  int? mqttReceived,
  int? mqttQueueFullDrops,
  int? mqttQuotaDrops,
  int? mqttElapsedMs,
  double? mqttBrokerSentPerSecond,
  int? routingSamples,
  int? queueP95UpperMicros,
  int? publishP95UpperMicros,
  int? mqttMaxLagMs,
  int? dataPipeWaitMs,
  double? cpu,
  double? ram,
  double? network,
  double? speed,
  String? reason,
});

extension CalibrationLoad on CalibrationStep {
  int get targetOps => rate * 2;

  String? brokerRate(String language) {
    final sent = mqttBrokerSentPerSecond;
    if (sent == null) return null;
    final rate = sent.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    return localized(
      language,
      'EMQX · $rate PUBLISH/с по всему брокеру',
      'EMQX · $rate PUBLISH/s sent broker-wide',
    );
  }

  String? brokerDrops(String language, {bool includeZero = true}) {
    String t(String ru, String en) => localized(language, ru, en);
    final counts = [
      if (mqttQueueFullDrops case final n? when includeZero || n > 0)
        t('переполнение очереди — $n', 'queue full — $n'),
      if (mqttQuotaDrops case final n? when includeZero || n > 0)
        t('превышение квоты — $n', 'quota exceeded — $n'),
    ];
    if (counts.isEmpty) return null;
    final scope = t(
      'Сбросы по всему брокеру EMQX за этап',
      'Broker-wide EMQX drops during the stage',
    );
    return "$scope · ${counts.join(', ')}";
  }
}

String calibrationPercent(double? value, {double? limit}) {
  if (value == null) return '—';
  final rounded = value.toStringAsFixed(2);
  if (limit != null && value > limit && double.parse(rounded) <= limit) {
    return '>${calibrationPercent(limit)}';
  }
  return '${rounded.replaceFirst(RegExp(r'\.?0+$'), '')}%';
}

String calibrationP95(int micros, String language) {
  final ms = (micros / 1000)
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'\.?0+$'), '');
  return 'p95 ≤ $ms ${localized(language, 'мс', 'ms')}';
}

String calibrationSpeed(num bytes, String language) {
  final mib = bytes / (1 << 20);
  return '${mib.toStringAsFixed(2)} ${localized(language, 'МиБ/с', 'MiB/s')}';
}

extension CalibrationResult on CalibrationRun {
  int get confirmedIndex => status == 'Success'
      ? steps.lastIndexWhere(
          (step) => step.reason == null && step.targetOps == ops,
        )
      : -1;

  int get limitingIndex {
    if (status == 'Running' || reason == 'max_rate') return -1;
    final q = ops;
    // A retry with a smaller window replaces the earlier result at that rate.
    final seen = <int>{};
    var closest = -1;
    for (var index = steps.length - 1; index >= 0; index--) {
      final step = steps[index];
      if (!seen.add(step.rate) || step.reason == null) continue;
      if (q == null) return index;
      if (step.targetOps > q &&
          (closest < 0 || step.rate < steps[closest].rate)) {
        closest = index;
      }
    }
    return closest;
  }

  CalibrationStep? get limitingStep {
    final index = limitingIndex;
    return index < 0 ? null : steps[index];
  }

  String get timestamp =>
      started.toUtc().toIso8601String().substring(0, 19).replaceFirst('T', ' ');

  String label(String language) {
    final result = switch (status) {
      'Success' => 'Q = $ops',
      'Running' => localized(language, 'В процессе', 'Running'),
      _ => localized(language, 'Ошибка', 'Failed'),
    };
    return '$timestamp UTC · $result';
  }

  String explanation(String language) => explanationLines(language).join(' ');

  List<String> explanationLines(String language) {
    String t(String ru, String en) => localized(language, ru, en);
    if (status == 'Running') {
      return [
        t(
          'Завершено этапов · ${steps.length}',
          'Stages completed · ${steps.length}',
        ),
      ];
    }
    final limit = limitingStep;
    final resource = switch (reason) {
      'cpu' => ('CPU', limit?.cpu),
      'ram' => ('RAM', limit?.ram),
      'network' => (t('Сеть', 'Network'), limit?.network),
      _ => null,
    };
    if (resource != null) {
      final (name, value) = resource;
      final threshold = calibrationPercent(resourceLimit);
      final actual = value == null
          ? ''
          : ' · ${calibrationPercent(value, limit: resourceLimit)}';
      return [
        t(
          '$name$actual при пороге $threshold',
          '$name$actual against a $threshold threshold',
        ),
      ];
    }
    if (reason == 'mqtt_delivery') {
      final deadline = seconds * 1000 + 50;
      return [
        t(
          'Цикл обработки сообщений отстал от графика.',
          'The message loop fell behind schedule.',
        ),
        if (limit?.brokerDrops(language, includeZero: false) case final drops?)
          '$drops.',
        if (limit?.mqttElapsedMs case final elapsed?
            when elapsed > deadline && limit!.mqttReceived == limit.expected)
          t(
            'Все ответы получены за $elapsed мс при лимите $deadline мс.',
            'All replies arrived in $elapsed ms, exceeding the $deadline ms limit.',
          )
        else ...[
          if (limit?.mqttSent case final sent?)
            t(
              'В клиент MQTT подано $sent из ${limit!.expected} сообщений.',
              'Submitted $sent of ${limit.expected} planned messages to the MQTT client.',
            ),
          if (limit?.mqttReceived case final n?)
            if (limit!.mqttSent case final sent?)
              t(
                'Получено $n из $sent ответов.',
                'Received $n of $sent replies.',
              )
            else
              t(
                'Получено $n ответов. План этапа — ${limit.expected} сообщений.',
                'Received $n replies. The stage target was ${limit.expected} messages.',
              ),
        ],
        if (limit?.mqttMaxLagMs case final lag?)
          t(
            'Пик отставания $lag мс при допуске 500 мс.',
            'Peak lag was $lag ms, with 500 ms allowed.',
          ),
      ];
    }
    if (reason == 'datapipe_timeout' && limit != null) {
      return [
        t(
          'DataPipe подтвердил ${limit.stored} из ${limit.expected} записей.',
          'DataPipe confirmed ${limit.stored} of ${limit.expected} writes.',
        ),
        if (limit.dataPipeWaitMs case final wait?)
          t(
            'Ожидание $wait мс при лимите 900 мс.',
            'Waited $wait ms, with 900 ms allowed.',
          ),
      ];
    }
    return [
      switch (reason) {
        'processing_timeout' => t(
          'За 900 мс UnitIO не подтвердил обработку всех сообщений.',
          'UnitIO did not confirm processing all messages within 900 ms.',
        ),
        'datapipe_timeout' => t(
          'DataPipe не успел подтвердить запись всех сообщений.',
          'DataPipe did not confirm all writes in time.',
        ),
        'max_rate' when mqttRateLimit != null => t(
          'Достигнут верхний предел теста · $mqttRateLimit сообщений/с. Фактическая производительность может быть выше.',
          'The test reached its maximum rate of $mqttRateLimit messages/s. Actual capacity may be higher.',
        ),
        'max_rate' => t(
          'Достигнут верхний предел теста. Фактическая производительность может быть выше.',
          'The test reached its maximum rate. Actual capacity may be higher.',
        ),
        'interrupted' => t('Замер прерван.', 'The test was interrupted.'),
        'limits' => t(
          'Не удалось прочитать лимиты ресурсов.',
          'Could not read the resource limits.',
        ),
        'measurement' => t(
          'Не удалось измерить нагрузку. Проверьте сетевые интерфейсы.',
          'Could not measure resource use. Check the network interfaces.',
        ),
        'launch' => t(
          'Не удалось запустить процесс калибровки.',
          'Could not start the calibration worker.',
        ),
        'mqtt' => t('Ошибка проверки MQTT.', 'The MQTT test failed.'),
        'mqtt_timeout' => t(
          'Время проверки MQTT истекло.',
          'The MQTT test timed out.',
        ),
        'datapipe' => t(
          'Ошибка записи в DataPipe.',
          'The DataPipe write failed.',
        ),
        'save' => t(
          'Не удалось сохранить результат.',
          'Could not save the result.',
        ),
        _ => t(
          'Причина остановки неизвестна.',
          'The reason for stopping is unknown.',
        ),
      },
    ];
  }
}
