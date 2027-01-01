import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'metrics.dart';
import 'rate_formula.dart';

enum _Details { costs, bonus }

class ScenarioInputs {
  final local = TextEditingController(text: '3600');
  final external = TextEditingController(text: '0');
  final mib = TextEditingController(text: '0');

  void dispose() {
    local.dispose();
    external.dispose();
    mib.dispose();
  }
}

class BillingScenario extends StatefulWidget {
  const BillingScenario({
    required this.rates,
    required this.bonus,
    required this.status,
    required this.explanation,
    this.bonusDetails,
    this.inputs,
    this.load,
    this.measured = false,
    this.comparison,
    this.comparedCosts,
    this.warning,
    super.key,
  });

  final HourlyRates rates;
  final BigInt bonus;
  final String status;
  final String explanation;
  final Widget Function()? bonusDetails;
  final ScenarioInputs? inputs;
  final BillingLoad? load;
  final bool measured;
  final Widget Function(BillingUsage)? comparison;
  final Widget Function(BillingUsage)? comparedCosts;
  final Widget? Function(BigInt daily)? warning;

  @override
  State<BillingScenario> createState() => _BillingScenarioState();
}

class _BillingScenarioState extends State<BillingScenario> {
  ScenarioInputs? _ownInputs;
  _Details? _details;

  @override
  void dispose() {
    _ownInputs?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final fields = widget.inputs ?? (_ownInputs ??= ScenarioInputs());
    final local = parseDecimal(fields.local.text, 0);
    final external = parseDecimal(fields.external.text, 0);
    final bytes = SizeUnit.mib.parse(fields.mib.text);
    Widget input(
      bool inline,
      String key,
      String label,
      TextEditingController controller,
      BigInt? value,
    ) => BillingField(
      label,
      controller,
      key: ValueKey('scenario-$key'),
      numeric: true,
      inlineLabel: inline,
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
        DetailSection(
          title: t('Калькулятор расходов', 'Cost calculator'),
          trailing: Tooltip(
            message: widget.explanation,
            child: WorkspaceStatusText(label: widget.status),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final inline = box.maxWidth < 610 * workspaceLabelScale(context);
              final fieldsForHour = [
                input(
                  inline,
                  'local',
                  t('Локальные сообщения/ч', 'Local messages/h'),
                  fields.local,
                  local,
                ),
                input(
                  inline,
                  'external',
                  t(
                    'Внешние сообщения/ч\u00a0×2',
                    'External messages/h\u00a0×2',
                  ),
                  fields.external,
                  external,
                ),
                input(
                  inline,
                  'mib',
                  t('Хранение, МиБ', 'Storage, MiB'),
                  fields.mib,
                  bytes,
                ),
              ];
              return inline
                  ? Column(spacing: 6, children: fieldsForHour)
                  : Row(
                      spacing: 16,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final field in fieldsForHour)
                          Expanded(child: field),
                      ],
                    );
            },
          ),
        ),
        if (local != null && external != null && bytes != null)
          ..._results(local, external, bytes),
      ],
    );
  }

  List<Widget> _results(BigInt local, BigInt external, BigInt bytes) {
    final vault = AppScope.of(context).vault;
    final unit = vault.billingUnit;
    String t(String ru, String en) => localized(vault.language, ru, en);
    final usage = BillingUsage.scenario(
      local: local,
      external: external,
      bytes: bytes,
    );
    final rates = widget.rates;
    final daily = rates.dailyCost(usage);
    final excess = positivePart(daily - widget.bonus);
    final comparison = widget.comparison;
    final bonusDetails = widget.bonusDetails;
    final beyond = t('Сверх бонуса за сутки', 'Beyond the daily bonus');
    Widget toggle(_Details section, String title) {
      final active = section == _details;
      return CatalogButton(
        selected: active,
        icon: active ? Icons.expand_less : Icons.expand_more,
        label: title,
        hint: section == _Details.costs
            ? 'billing-breakdown'
            : 'billing-coverage',
        onPressed: () => setState(() => _details = active ? null : section),
      );
    }

    return [
      if (comparison != null)
        WorkspaceSurface(
          padding: const EdgeInsets.all(12),
          child: comparison(usage),
        )
      else
        WorkspaceStatisticsStrip(
          id: 'billing-forecast',
          fillLastRow: true,
          tiles: [
            amountTile(
              id: 'hour',
              label: t('Итого за час', 'Hourly total'),
              color: spendingColor,
              wei: rates.hourlyCost(usage),
              unit: unit,
            ),
            amountTile(
              id: 'day',
              label: t('За сутки', 'Daily estimate'),
              color: mainBalanceColor,
              wei: daily,
              unit: unit,
            ),
            if (excess == BigInt.zero)
              StatisticsTile(
                id: 'excess',
                label: beyond,
                color: availableColor,
                value: t('Бонусов хватит', 'Covered by bonus'),
              )
            else
              amountTile(
                id: 'excess',
                label: beyond,
                color: spendingColor,
                wei: excess,
                unit: unit,
              ),
          ],
        ),
      ?widget.warning?.call(daily),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          toggle(_Details.costs, t('Как получилась сумма', 'Cost breakdown')),
          if (bonusDetails != null)
            toggle(
              _Details.bonus,
              t('На что хватит бонуса', 'What the bonus covers'),
            ),
        ],
      ),
      if (_details == _Details.costs) ...[
        BillingRatesStrip(
          id: 'billing-rates',
          messages: rates.messageRate,
          storage: rates.storageRate,
        ),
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
      if (_details == _Details.bonus && bonusDetails != null) bonusDetails(),
    ];
  }
}
