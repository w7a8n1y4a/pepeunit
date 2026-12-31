import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'rate_formula.dart';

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
    (String, String, String) rate(
      String label,
      String Function(BillingRates) format,
    ) => (label, left == null ? '—' : format(left), format(right));
    Widget table(List<(String, String, String)> rows) => _ComparisonTable(
      headers: (
        t('Показатель', 'Metric'),
        widget.active ? t('Сейчас', 'Now') : t('Сохранено', 'Saved'),
        t('После изменения', 'After change'),
      ),
      compare: changed,
      rows: rows,
    );

    final local = parseDecimal(_scenario['local']!.text, 0);
    final external = parseDecimal(_scenario['external']!.text, 0);
    final bytes = SizeUnit.mib.parse(_scenario['mib']!.text);
    final usage = local == null || external == null || bytes == null
        ? null
        : BillingUsage.scenario(local: local, external: external, bytes: bytes);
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
    String amount(BigInt wei) => CurrencyUnit.eth.amount(wei);
    String excess(BillingRates r) {
      final value = r.dailyExcess(usage!);
      return value == BigInt.zero
          ? t('Бонусов хватит', 'Covered by bonus')
          : amount(value);
    }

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
          Text(
            t(
              'Один пользователь за час. Сложите входящие и исходящие сообщения.',
              'One user over one hour. Count both incoming and outgoing messages.',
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
                t('Хранение на конец часа, МиБ', 'Storage at hour end, MiB'),
                bytes,
              ),
            ],
          ),
          if (usage != null) ...[
            const Divider(height: 1, color: workspaceBorder),
            table([
              (
                t('Нагрузка и множитель K', 'Load and multiplier K'),
                loadSummary(before, preview.samples.isNotEmpty, language),
                loadSummary(after, preview.samples.isNotEmpty, language),
              ),
              rate(
                t('Итого за час', 'Hourly total'),
                (r) => amount(r.hourlyCost(usage)),
              ),
              rate(
                t('За 24 таких часа', 'For 24 identical hours'),
                (r) => amount(r.dailyCost(usage)),
              ),
              rate(
                t('Сверх бонуса за сутки', 'Beyond the daily bonus'),
                excess,
              ),
            ]),
            Text(
              t(
                'Прогноз при постоянной нагрузке, без учёта личных лимитов. Расчёт не меняет настройки.',
                'Assumes constant load and excludes personal limits. This example does not change settings.',
              ),
              style: const TextStyle(color: workspaceSecondary),
            ),
            _Details(
              title: t('Как получилась сумма', 'Cost breakdown'),
              content: () => [
                RateFormula(
                  load: after,
                  measured: preview.samples.isNotEmpty,
                  plan: next,
                  local: local!,
                  external: external!,
                  usage: usage,
                ),
                table([
                  rate(
                    t('Сообщения за час', 'Messages per hour'),
                    (r) => r.messagesCost(usage.messages).estimate,
                  ),
                  rate(
                    t('Хранение за час', 'Storage per hour'),
                    (r) => r.storageCost(usage.bytes).estimate,
                  ),
                  rate(
                    t('Бонус на сутки', 'Daily bonus'),
                    (r) => amount(r.plan.bonus),
                  ),
                ]),
              ],
            ),
          ],
          _Details(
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
                  (r) => r.coveredMessagesPerSecond(),
                ),
                rate(
                  t('Только хранение, МиБ', 'Storage only, MiB'),
                  (r) => SizeUnit.mib.format(r.coveredBytes),
                ),
                rate(
                  t(
                    'Поровну, сообщений/с + МиБ',
                    'Even split, messages/s + MiB',
                  ),
                  (r) =>
                      '${r.coveredMessagesPerSecond(half: true)} + ${SizeUnit.mib.format(r.coveredBytes ~/ BigInt.two)}',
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
                      return '${totals.covered} / ${totals.users}';
                    },
                  ),
                  rate(
                    t('Всего сверх бонусов', 'Total beyond bonuses'),
                    (r) => amount(_replay(r.plan).excess),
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

class _Details extends StatelessWidget {
  const _Details({required this.title, required this.content});
  final String title;
  final List<Widget> Function() content;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: ValueKey(title),
    tilePadding: EdgeInsets.zero,
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    title: Text(title),
    children: [
      Builder(
        builder: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: content(),
        ),
      ),
      const SizedBox(height: 12),
    ],
  );
}

class _ComparisonTable extends StatelessWidget {
  const _ComparisonTable({
    required this.headers,
    required this.rows,
    required this.compare,
  });
  final (String, String, String) headers;
  final List<(String, String, String)> rows;
  final bool compare;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      Widget cell(String text, {bool heading = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: Text(
          text,
          style: TextStyle(color: heading ? workspaceSecondary : null),
        ),
      );
      if (!compare) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final (label, value, _) in rows) BillingLine(label, value),
          ],
        );
      }
      if (box.maxWidth < 440) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(child: cell(headers.$2, heading: true)),
                Expanded(child: cell(headers.$3, heading: true)),
              ],
            ),
            for (final (name, now, after) in rows) ...[
              const Divider(height: 1, color: workspaceBorder),
              Text(name, style: const TextStyle(color: workspaceSecondary)),
              Row(
                children: [
                  Expanded(child: Text(now)),
                  Expanded(child: Text(after)),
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
          for (final row in [headers, ...rows])
            TableRow(
              children: [
                for (final value in [row.$1, row.$2, row.$3])
                  cell(value, heading: row == headers),
              ],
            ),
        ],
      );
    },
  );
}
