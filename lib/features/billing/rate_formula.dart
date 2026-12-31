import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'metrics.dart';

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
    required this.rates,
    required this.bonus,
    required this.local,
    required this.external,
    required this.usage,
    this.comparedCosts,
    super.key,
  });

  final BillingLoad? load;
  final bool measured;
  final HourlyRates rates;
  final BigInt bonus;
  final BigInt local;
  final BigInt external;
  final BillingUsage usage;
  final Widget? comparedCosts;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final storage = SizeUnit.mib.format(usage.bytes);
    final plan = switch (rates) {
      BillingRates(:final plan) => plan,
      _ => null,
    };
    final messages = usage.messages;
    final capacity = plan == null ? null : SizeUnit.mib.format(plan.capacity);
    final currentLoad = load;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        BillingGrid(
          minWidth: 235,
          children: [
            _Component(
              label: t('Сообщения с учётом веса', 'Weighted messages'),
              icon: Icons.forum_outlined,
              color: bonusColor,
              equation: '$local + 2 × $external = $messages',
              note: plan == null
                  ? t(
                      'Количество делим на 3 600 и умножаем на ставку за сообщения.',
                      'Divide the count by 3,600 and multiply by the message rate.',
                    )
                  : t(
                      '$messages из ${plan.messagesPerHour} за час (${_share(messages, plan.messagesPerHour)})',
                      '$messages of ${plan.messagesPerHour} per hour (${_share(messages, plan.messagesPerHour)})',
                    ),
            ),
            _Component(
              label: t('Хранение к концу часа', 'Storage at hour end'),
              icon: Icons.storage_outlined,
              color: mainBalanceColor,
              equation: t(
                '$storage МиБ · ${usage.bytes} байт',
                '$storage MiB · ${usage.bytes} bytes',
              ),
              note: plan == null
                  ? t(
                      'Объём в байтах делим на 1 000 000 000 и умножаем на ставку за ГБ.',
                      'Divide the bytes by 1,000,000,000 and multiply by the rate per GB.',
                    )
                  : t(
                      '$storage из $capacity МиБ в обеих базах (${_share(usage.bytes, plan.capacity)})',
                      '$storage of $capacity MiB across both databases (${_share(usage.bytes, plan.capacity)})',
                    ),
            ),
          ],
        ),
        if (plan != null && currentLoad != null) ...[
          Text(
            t(
              'Расход за час = цена 1% за час × сумма долей в процентах × K',
              'Hourly cost = hourly price per 1% × sum of percentages × K',
            ),
            style: workspaceTableTitle,
          ),
          BillingLine.rate(
            t('Цена 1% за час · P / 24', 'Hourly price per 1% · P / 24'),
            plan.hourlyPricePerPercent,
          ),
          Text(
            measured
                ? t(
                    'K ≈ ${_short(currentLoad.multiplier)} по самой высокой средней загрузке за 10 минут. За час инстанс усредняет минутные множители.',
                    'K ≈ ${_short(currentLoad.multiplier)} from the highest 10-minute average load. The hourly charge uses the mean of the minute multipliers.',
                  )
                : t(
                    'Пока нет замеров, для примера берём K = 1.',
                    'Until samples arrive the estimate uses K = 1.',
                  ),
            style: const TextStyle(color: workspaceSecondary),
          ),
        ] else
          Text(
            t(
              '1 ГБ = 1 000 000 000 байт. 1 МиБ = 1 048 576 байт.',
              '1 GB = 1,000,000,000 bytes. 1 MiB = 1,048,576 bytes.',
            ),
            style: const TextStyle(color: workspaceSecondary),
          ),
        const Divider(height: 1, color: workspaceBorder),
        Text(
          t('Из чего складывается расход', 'Cost components'),
          style: workspaceTableTitle,
        ),
        if (comparedCosts case final comparison?)
          comparison
        else ...[
          BillingLine.rate(
            t('Сообщения за час', 'Messages per hour'),
            rates.messagesCost(messages),
          ),
          BillingLine.rate(
            t('Хранение за час', 'Storage per hour'),
            rates.storageCost(usage.bytes),
          ),
          BillingLine.amount(t('Бонус на сутки', 'Daily bonus'), bonus),
        ],
        Text(
          t(
            'Складываем обе суммы за час, округляем до wei и умножаем на 24. Из прогноза за сутки вычитаем ежедневный бонус.',
            'Add both hourly charges, round to wei and multiply by 24. Subtract the daily bonus to find the excess.',
          ),
          style: const TextStyle(color: workspaceSecondary),
        ),
      ],
    );
  }
}

class _Component extends StatelessWidget {
  const _Component({
    required this.label,
    required this.icon,
    required this.color,
    required this.equation,
    required this.note,
  });

  final String label;
  final IconData icon;
  final Color color;
  final String equation;
  final String note;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(12),
    color: color.withValues(alpha: .4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(icon, size: 18, color: color),
            Expanded(child: Text(label, style: workspaceTableHeading)),
          ],
        ),
        Text(
          equation,
          style: TextStyle(
            color: color,
            fontSize: 20,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(note, style: const TextStyle(color: workspaceSecondary)),
      ],
    ),
  );
}
