import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';

String _short(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String _share(BigInt used, BigInt capacity) {
  final scaled = used * BigInt.from(10000);
  if (scaled > BigInt.zero && scaled < capacity) return '<0.01%';
  return '${formatDecimal((scaled + (capacity >> 1)) ~/ capacity, 2)}%';
}

String loadSummary(BillingLoad load, bool measured, String language) {
  if (!measured) {
    return localized(language, 'Нет замеров · ×1', 'No samples · ×1');
  }
  final resource = switch (load.bottleneck) {
    Resource.cpu => 'CPU',
    Resource.ram => 'RAM',
    Resource.network => localized(language, 'Сеть', 'Network'),
    Resource.disk => localized(language, 'Диск', 'Disk'),
  };
  final percent = _short(load.percentages[load.bottleneck]!);
  return '$resource $percent% · ×${_short(load.multiplier)}';
}

class RateFormula extends StatelessWidget {
  const RateFormula({
    required this.load,
    required this.measured,
    required this.plan,
    required this.local,
    required this.external,
    required this.usage,
    super.key,
  });

  final BillingLoad load;
  final bool measured;
  final BillingPlan plan;
  final BigInt local;
  final BigInt external;
  final BillingUsage usage;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final capacity = SizeUnit.mib.format(plan.capacity);
    final storage = SizeUnit.mib.format(usage.bytes);
    final price = plan.hourlyPricePerPercent.estimate;
    final messageShare = _share(usage.messages, plan.messagesPerHour);
    final storageShare = _share(usage.bytes, plan.capacity);
    final k = _short(load.multiplier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          t(
            'Расход за час = цена 1% за час × сумма долей в процентах × K',
            'Hourly cost = hourly price per 1% × sum of percentages × K',
          ),
          style: workspaceTableTitle,
        ),
        Text(
          t(
            'Цена 1% за час · P / 24 · $price',
            'Hourly price per 1% · P / 24 · $price',
          ),
        ),
        Text(
          t(
            'Сообщения · $local + 2 × $external = ${usage.messages} из ${plan.messagesPerHour} за час ($messageShare).',
            'Messages · $local + 2 × $external = ${usage.messages} of ${plan.messagesPerHour} per hour ($messageShare).',
          ),
        ),
        Text(
          t(
            'Хранение · $storage из $capacity МиБ в обеих базах ($storageShare).',
            'Storage · $storage of $capacity MiB across both databases ($storageShare).',
          ),
        ),
        if (measured)
          Text(
            t(
              'K ≈ $k по самой высокой средней загрузке за 10 минут. За час инстанс усредняет минутные множители.',
              'K ≈ $k from the highest 10-minute average load. The hourly charge uses the mean of the minute multipliers.',
            ),
          )
        else
          Text(
            t(
              'Пока нет замеров, для примера берём K = 1.',
              'Until samples arrive the estimate uses K = 1.',
            ),
          ),
        Text(
          t('Суммы с учётом K', 'Amounts including K'),
          style: workspaceTableTitle,
        ),
      ],
    );
  }
}
