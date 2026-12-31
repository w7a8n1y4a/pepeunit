import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'metrics.dart';
import 'rate_formula.dart';
import 'scenario.dart';

class BillingCalculator extends StatefulWidget {
  const BillingCalculator({
    required this.active,
    required this.current,
    required this.proposed,
    required this.preview,
    super.key,
  });
  final bool active;
  final BillingPlan current;
  final BillingPlan? proposed;
  final BillingPreview preview;
  @override
  State<BillingCalculator> createState() => _BillingCalculatorState();
}

class _BillingCalculatorState extends State<BillingCalculator> {
  final _replays = <(BigInt, BigInt, BigInt, BigInt), BillingReplay>{};
  BillingReplay _replay(BillingPlan plan) {
    final key = (plan.price, plan.bonus, plan.capacity, plan.ops);
    if (_replays.length >= 4 && !_replays.containsKey(key)) {
      _replays.remove(_replays.keys.first);
    }
    return _replays.putIfAbsent(key, () => plan.replay(widget.preview.hours));
  }

  @override
  void didUpdateWidget(BillingCalculator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.preview, widget.preview)) _replays.clear();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final current = widget.current;
    final next = widget.proposed;
    final preview = widget.preview;
    final title = t('Калькулятор расходов', 'Cost calculator');
    if (next == null || !next.available) {
      return DetailSection(
        title: title,
        child: Text(
          current.ops == BigInt.zero
              ? t(
                  'Расчёт появится после калибровки.',
                  'Run calibration to see an estimate.',
                )
              : t(
                  'Укажите цену и проверьте лимиты ресурсов.',
                  'Set a price and check the resource limits.',
                ),
        ),
      );
    }
    final before = BillingLoad.fromSamples(preview.samples, current);
    final after = BillingLoad.fromSamples(preview.samples, next);
    final changed =
        current.price != next.price ||
        current.bonus != next.bonus ||
        current.capacity != next.capacity ||
        current.traffic != next.traffic ||
        current.speed != next.speed;
    final left = current.available
        ? current.rates(scaledMultiplier(before.multiplier))
        : null;
    final right = next.rates(scaledMultiplier(after.multiplier));
    (String, Widget, Widget) rate(
      String label,
      Widget Function(BillingRates) format,
    ) => (label, left == null ? const Text('—') : format(left), format(right));
    Widget table(List<(String, Widget, Widget)> rows) => _ComparisonTable(
      headers: (
        t('Показатель', 'Metric'),
        widget.active ? t('Сейчас', 'Now') : t('Сохранено', 'Saved'),
        t('После изменения', 'After change'),
      ),
      compare: changed,
      rows: rows,
    );

    return DetailSection(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (!widget.active)
            Text(
              t(
                'Биллинг выключен. Расчёт показывает расходы при включённом тарифе.',
                'Billing is off. These estimates show what users would pay if billing were enabled.',
              ),
              style: const TextStyle(color: workspaceSecondary),
            ),
          BillingScenario(
            rates: right,
            bonus: next.bonus,
            description: changed
                ? t(
                    'Ставки рассчитаны по новым параметрам при постоянной нагрузке, без учёта личных лимитов. Изменения ещё не сохранены.',
                    'Rates use the proposed settings at constant load and exclude personal limits. Changes have not been saved.',
                  )
                : t(
                    'Прогноз при постоянной нагрузке, без учёта личных лимитов. Расчёт не меняет настройки.',
                    'Assumes constant load and excludes personal limits. This estimate does not change settings.',
                  ),
            load: after,
            measured: preview.samples.isNotEmpty,
            comparison: !changed
                ? null
                : (usage) => table([
                    (
                      t('Нагрузка и множитель K', 'Load and multiplier K'),
                      Text(
                        loadSummary(
                          before,
                          preview.samples.isNotEmpty,
                          language,
                        ),
                      ),
                      Text(
                        loadSummary(
                          after,
                          preview.samples.isNotEmpty,
                          language,
                        ),
                      ),
                    ),
                    rate(
                      t('Итого за час', 'Hourly total'),
                      (r) => BillingAmount(r.hourlyCost(usage)),
                    ),
                    rate(
                      t('За 24 таких часа', 'For 24 identical hours'),
                      (r) => BillingAmount(r.dailyCost(usage)),
                    ),
                    rate(
                      t('Сверх бонуса за сутки', 'Beyond the daily bonus'),
                      (r) => r.dailyExcess(usage) == BigInt.zero
                          ? Text(t('Бонусов хватит', 'Covered by bonus'))
                          : BillingAmount(r.dailyExcess(usage)),
                    ),
                  ]),
            comparedCosts: !changed
                ? null
                : (usage) => table([
                    rate(
                      t('Сообщения за час', 'Messages per hour'),
                      (r) => BillingAmount.rate(r.messagesCost(usage.messages)),
                    ),
                    rate(
                      t('Хранение за час', 'Storage per hour'),
                      (r) => BillingAmount.rate(r.storageCost(usage.bytes)),
                    ),
                    rate(
                      t('Бонус на сутки', 'Daily bonus'),
                      (r) => BillingAmount(r.plan.bonus),
                    ),
                  ]),
          ),
          CalculationDetails(
            icon: Icons.redeem_outlined,
            title: t('На что хватит бонуса', 'What the bonus covers'),
            content: () => [
              Text(
                t(
                  'При такой же нагрузке весь день',
                  'At the same load all day',
                ),
                style: workspaceTableTitle,
              ),
              table([
                rate(
                  t('Только сообщения, шт/с', 'Messages only, per second'),
                  (r) => Text(r.coveredMessagesPerSecond()),
                ),
                rate(
                  t('Только хранение, МиБ', 'Storage only, MiB'),
                  (r) => Text(SizeUnit.mib.format(r.coveredBytes)),
                ),
                rate(
                  t(
                    'Поровну, сообщений/с + МиБ',
                    'Even split, messages/s + MiB',
                  ),
                  (r) => Text(
                    '${r.coveredMessagesPerSecond(half: true)} + ${SizeUnit.mib.format(r.coveredBytes ~/ BigInt.two)}',
                  ),
                ),
              ]),
              if (preview.hours.isEmpty)
                Text(
                  t(
                    'За предыдущие сутки UTC пока нет данных.',
                    'No usage data for the previous UTC day yet.',
                  ),
                )
              else ...[
                Text(
                  t(
                    'За вчера по UTC при фактической нагрузке каждого часа',
                    'Yesterday in UTC at actual hourly load',
                  ),
                  style: workspaceTableTitle,
                ),
                table([
                  rate(
                    t(
                      'Пользователи в пределах бонуса',
                      'Users covered by bonus',
                    ),
                    (r) {
                      final totals = _replay(r.plan);
                      return Text('${totals.covered} / ${totals.users}');
                    },
                  ),
                  rate(
                    t('Всего сверх бонусов', 'Total beyond bonuses'),
                    (r) => BillingAmount(_replay(r.plan).excess),
                  ),
                ]),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ComparisonTable extends StatelessWidget {
  const _ComparisonTable({
    required this.headers,
    required this.rows,
    required this.compare,
  });
  final (String, String, String) headers;
  final List<(String, Widget, Widget)> rows;
  final bool compare;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      Widget cell(Widget child, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: color),
          child: child,
        ),
      );
      Widget heading(String text) =>
          cell(Text(text), color: workspaceSecondary);
      if (!compare) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final (label, value, _) in rows)
              BillingLine.custom(label, value),
          ],
        );
      }
      if (box.maxWidth < 480 * workspaceLabelScale(context)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(child: heading(headers.$2)),
                Expanded(child: heading(headers.$3)),
              ],
            ),
            for (final (name, now, after) in rows) ...[
              const Divider(height: 1, color: workspaceBorder),
              Text(name, style: const TextStyle(color: workspaceSecondary)),
              Row(
                children: [
                  Expanded(child: cell(now)),
                  Expanded(child: cell(after, color: bonusColor)),
                ],
              ),
            ],
          ],
        );
      }
      return Table(
        columnWidths: const {0: FlexColumnWidth(1.3)},
        border: const TableBorder(
          horizontalInside: BorderSide(color: workspaceBorder),
        ),
        children: [
          TableRow(
            children: [
              heading(headers.$1),
              heading(headers.$2),
              heading(headers.$3),
            ],
          ),
          for (final (name, now, after) in rows)
            TableRow(
              children: [
                cell(Text(name)),
                cell(now),
                cell(after, color: bonusColor),
              ],
            ),
        ],
      );
    },
  );
}
