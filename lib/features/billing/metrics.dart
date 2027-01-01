import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../locale/languages.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';

const bonusColor = Color(0xFF68DBC8);
const mainBalanceColor = Color(0xFFC19AFF);
const spendingColor = Color(0xFFFFBB70);
const availableColor = Color(0xFF9ED493);

StatisticsTile amountTile({
  required String id,
  required String label,
  required BigInt wei,
  required CurrencyUnit unit,
  required Color color,
}) {
  final value = displayAmount(wei, unit);
  final exact = unit.amount(wei);
  return StatisticsTile(
    id: id,
    label: label,
    value: value,
    color: color,
    hint: exact == value ? unit.other.amount(wei) : exact,
  );
}

class BillingRatesStrip extends StatelessWidget {
  const BillingRatesStrip({
    required this.id,
    required this.messages,
    required this.storage,
    this.dailyBonus,
    super.key,
  });

  final String id;
  final PublishedRate? messages;
  final PublishedRate? storage;
  final PublishedRate? dailyBonus;

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    final unit = vault.billingUnit;
    String t(String ru, String en) => localized(vault.language, ru, en);
    StatisticsTile tile(
      String key,
      String label,
      PublishedRate? rate,
      Color color,
    ) {
      if (rate == null) {
        return StatisticsTile(
          id: key,
          label: label,
          value: '—',
          color: workspaceSecondary,
          hint: t('Ставка ещё не опубликована', 'Rate not published yet'),
        );
      }
      final value = rate.display(unit);
      return StatisticsTile(
        id: key,
        label: label,
        value: value,
        color: color,
        hint: rate.amount == value ? rate.exact(unit.other) : rate.amount,
      );
    }

    return WorkspaceStatisticsStrip(
      id: id,
      fillLastRow: true,
      tiles: [
        tile(
          'messages',
          t('3 600 сообщений', '3,600 messages'),
          messages,
          bonusColor,
        ),
        tile(
          'storage',
          t('1 ГБ за час', '1 GB for 1 hour'),
          storage,
          mainBalanceColor,
        ),
        if (dailyBonus case final rate?)
          tile('bonus', t('Бонус в день', 'Daily bonus'), rate, availableColor),
      ],
    );
  }
}

class BalancePair extends StatelessWidget {
  const BalancePair({
    required this.bonus,
    required this.main,
    required this.unit,
    this.textKey,
    this.compact = false,
    super.key,
  });

  final BigInt bonus;
  final BigInt main;
  final CurrencyUnit unit;
  final Key? textKey;
  final bool compact;

  String label(String language) => localized(
    language,
    'Бонусы ${unit.amount(bonus)} · Основной ${unit.amount(main)}',
    'Bonus ${unit.amount(bonus)} · Main ${unit.amount(main)}',
  );

  TextStyle get _style => TextStyle(
    fontSize: compact ? 15 : 17,
    height: 1.15,
    color: workspaceSecondary,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  TextSpan get _text => TextSpan(
    children: [
      TextSpan(
        text: compactBalance(bonus, unit),
        style: const TextStyle(color: bonusColor),
      ),
      const TextSpan(text: ' + '),
      TextSpan(
        text: compactBalance(main, unit),
        style: const TextStyle(color: mainBalanceColor),
      ),
      TextSpan(text: ' ${unit.symbol}'),
    ],
  );

  double width(BuildContext context) => TextPainter.computeWidth(
    text: TextSpan(
      style: DefaultTextStyle.of(context).style.merge(_style),
      children: [_text],
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );

  @override
  Widget build(BuildContext context) {
    final pair = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(_text, key: textKey, style: _style, maxLines: 1),
    );
    return compact
        ? pair
        : Tooltip(
            message: label(AppScope.of(context).vault.language),
            child: pair,
          );
  }
}
