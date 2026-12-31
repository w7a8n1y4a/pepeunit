import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'metrics.dart';
import 'rate_formula.dart';

class RateCards extends StatelessWidget {
  const RateCards({required this.messages, required this.storage, super.key});

  final PublishedRate? messages;
  final PublishedRate? storage;

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    final unit = vault.billingUnit;
    String t(String ru, String en) => localized(vault.language, ru, en);
    Widget metric(
      PublishedRate rate,
      String label,
      IconData icon,
      Color color,
    ) {
      final value = rate.display(unit);
      final exact = rate.exact(unit);
      return BillingMetric(
        label: label,
        color: color,
        icon: icon,
        value: value,
        exact: value == exact ? rate.exact(unit.other) : exact,
      );
    }

    return BillingGrid(
      minWidth: 215,
      children: [
        if (messages case final rate?)
          metric(
            rate,
            t('3 600 локальных сообщений', '3,600 local messages'),
            Icons.forum_outlined,
            bonusColor,
          ),
        if (storage case final rate?)
          metric(
            rate,
            t('1 ГБ хранения за час', '1 GB of storage per hour'),
            Icons.storage_outlined,
            mainBalanceColor,
          ),
      ],
    );
  }
}

class BillingScenario extends StatefulWidget {
  const BillingScenario({
    required this.rates,
    required this.bonus,
    required this.description,
    this.load,
    this.measured = false,
    this.comparison,
    this.comparedCosts,
    this.warning,
    super.key,
  });

  final HourlyRates rates;
  final BigInt bonus;
  final String description;
  final BillingLoad? load;
  final bool measured;
  final Widget Function(BillingUsage)? comparison;
  final Widget Function(BillingUsage)? comparedCosts;
  final Widget? Function(BigInt daily)? warning;

  @override
  State<BillingScenario> createState() => _BillingScenarioState();
}

class _BillingScenarioState extends State<BillingScenario> {
  final _scenario = {
    'local': TextEditingController(text: '3600'),
    'external': TextEditingController(text: '0'),
    'mib': TextEditingController(text: '0'),
  };

  @override
  void dispose() {
    for (final controller in _scenario.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final local = parseDecimal(_scenario['local']!.text, 0);
    final external = parseDecimal(_scenario['external']!.text, 0);
    final bytes = SizeUnit.mib.parse(_scenario['mib']!.text);
    final rates = widget.rates;
    Widget input(String key, String label, BigInt? value) => BillingField(
      label,
      _scenario[key]!,
      key: ValueKey('scenario-$key'),
      numeric: true,
      onChanged: (_) => setState(() {}),
      error: value != null
          ? null
          : key == 'mib'
          ? t('Укажите объём от нуля', 'Enter a nonnegative size')
          : t(
              'Укажите целое число от нуля',
              'Enter a nonnegative whole number',
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        RateCards(messages: rates.messageRate, storage: rates.storageRate),
        Text(
          widget.description,
          style: const TextStyle(color: workspaceSecondary),
        ),
        if (widget.load case final load? when widget.comparison == null)
          BillingLine(
            t('Нагрузка и множитель K', 'Load and multiplier K'),
            loadSummary(load, widget.measured, language),
          ),
        const Divider(height: 1, color: workspaceBorder),
        Text(
          t('Нагрузка за один час', 'One hour of usage'),
          style: workspaceTableTitle,
        ),
        Text(
          t(
            'Сложите отправленные и полученные сообщения каждого типа. Калькулятор удвоит число сообщений между инстансами.',
            'Add up sent and received messages for each type. The calculator counts messages between instances twice.',
          ),
        ),
        BillingGrid(
          minWidth: 190,
          children: [
            input('local', t('Локальные сообщения', 'Local messages'), local),
            input(
              'external',
              t('Между инстансами ×2', 'Between instances ×2'),
              external,
            ),
            input(
              'mib',
              t('На диске к концу часа, МиБ', 'Stored at hour end, MiB'),
              bytes,
            ),
          ],
        ),
        Text(
          t(
            'Укажите весь объём сохранённых данных к концу часа. Если из 100 МиБ вы удалили 20 МиБ, введите 80.',
            'Enter the total data stored at the end of the hour. If you stored 100 MiB and deleted 20 MiB, enter 80.',
          ),
          style: const TextStyle(color: workspaceSecondary),
        ),
        if (local != null && external != null && bytes != null) ...[
          const Divider(height: 1, color: workspaceBorder),
          ..._results(local, external, bytes),
        ],
      ],
    );
  }

  List<Widget> _results(BigInt local, BigInt external, BigInt bytes) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final usage = BillingUsage.scenario(
      local: local,
      external: external,
      bytes: bytes,
    );
    final rates = widget.rates;
    final daily = rates.dailyCost(usage);
    final excess = positivePart(daily - widget.bonus);
    return [
      widget.comparison?.call(usage) ??
          BillingGrid(
            minWidth: 205,
            children: [
              BillingMetric.amount(
                label: t('Итого за час', 'Hourly total'),
                icon: Icons.schedule,
                color: spendingColor,
                wei: rates.hourlyCost(usage),
              ),
              BillingMetric.amount(
                label: t('За 24 таких часа', 'For 24 identical hours'),
                icon: Icons.today_outlined,
                color: mainBalanceColor,
                wei: daily,
              ),
              if (excess == BigInt.zero)
                BillingMetric(
                  label: t('Сверх бонуса за сутки', 'Beyond the daily bonus'),
                  icon: Icons.redeem_outlined,
                  color: availableColor,
                  value: t('Бонусов хватит', 'Covered by bonus'),
                )
              else
                BillingMetric.amount(
                  label: t('Сверх бонуса за сутки', 'Beyond the daily bonus'),
                  icon: Icons.redeem_outlined,
                  color: spendingColor,
                  wei: excess,
                ),
            ],
          ),
      ?widget.warning?.call(daily),
      CalculationDetails(
        title: t('Как получилась сумма', 'Cost breakdown'),
        icon: Icons.calculate_outlined,
        content: () => [
          RateFormula(
            local: local,
            external: external,
            usage: usage,
            rates: rates,
            bonus: widget.bonus,
            load: widget.load,
            measured: widget.measured,
            comparedCosts: widget.comparedCosts?.call(usage),
          ),
        ],
      ),
    ];
  }
}

class CalculationDetails extends StatelessWidget {
  const CalculationDetails({
    required this.title,
    required this.icon,
    required this.content,
    super.key,
  });
  final String title;
  final IconData icon;
  final List<Widget> Function() content;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 12),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    leading: Icon(icon, color: bonusColor),
    title: Text(title, style: workspaceTableTitle),
    children: [
      Builder(
        builder: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: content(),
        ),
      ),
    ],
  );
}
