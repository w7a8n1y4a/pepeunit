import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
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
    final share = rates.messageShare(usage);
    final percent = share == null ? null : (100 * share).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        DetailSection(
          title: t('Из чего складывается расход', 'Cost components'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              if (percent != null) ...[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    Text(
                      t('Сообщения · $percent%', 'Messages · $percent%'),
                      style: const TextStyle(color: bonusColor),
                    ),
                    Text(
                      t(
                        'Хранение · ${100 - percent}%',
                        'Storage · ${100 - percent}%',
                      ),
                      style: const TextStyle(color: mainBalanceColor),
                    ),
                  ],
                ),
                LinearProgressIndicator(
                  value: share,
                  color: bonusColor,
                  backgroundColor: mainBalanceColor,
                  semanticsLabel: t(
                    'Доля расходов на сообщения',
                    'Messaging share of costs',
                  ),
                ),
              ],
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
            ],
          ),
        ),
        DetailSection(
          title: t('Расчёт за час', 'Hourly calculation'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              BillingLine(
                t('Сообщения с учётом веса', 'Weighted messages'),
                '$local + 2 × $external = $messages',
              ),
              BillingLine(
                t('Объём на конец часа', 'Stored at hour end'),
                t(
                  '$storage МиБ · ${usage.bytes} байт',
                  '$storage MiB · ${usage.bytes} bytes',
                ),
              ),
              if (plan != null) ...[
                BillingLine(
                  t('Загрузка UnitIO', 'UnitIO load'),
                  t(
                    '$messages из ${plan.messagesPerHour} за час (${_share(messages, plan.messagesPerHour)})',
                    '$messages of ${plan.messagesPerHour} per hour (${_share(messages, plan.messagesPerHour)})',
                  ),
                ),
                BillingLine(
                  t('Место в базах', 'Database space'),
                  t(
                    '$storage из $capacity МиБ (${_share(usage.bytes, plan.capacity)})',
                    '$storage of $capacity MiB (${_share(usage.bytes, plan.capacity)})',
                  ),
                ),
                BillingLine.rate(
                  t('Цена 1% за час · P / 24', 'Hourly price per 1% · P / 24'),
                  plan.hourlyPricePerPercent,
                ),
                if (load case final current?)
                  BillingLine(
                    t('Множитель K', 'Multiplier K'),
                    loadSummary(current, measured, language),
                  ),
                Text(
                  t(
                    'За час = цена 1% × сумма долей в процентах × K',
                    'Hourly total = price per 1% × sum of percentages × K',
                  ),
                ),
              ] else ...[
                BillingLine(
                  t('Сообщения', 'Messages'),
                  t('Количество ÷ 3 600 × ставка', 'Count ÷ 3,600 × rate'),
                ),
                BillingLine(
                  t('Хранение', 'Storage'),
                  t(
                    'Байты ÷ 1 000 000 000 × ставка',
                    'Bytes ÷ 1,000,000,000 × rate',
                  ),
                ),
              ],
              Text(
                t(
                  'За сутки = расход за час с округлением до wei × 24',
                  'Daily total = hourly total rounded to wei × 24',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
