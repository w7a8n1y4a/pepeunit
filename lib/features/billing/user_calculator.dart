import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'scenario.dart';

class UserCalculator extends StatelessWidget {
  const UserCalculator({
    required this.account,
    required this.messages,
    required this.storage,
    super.key,
  });

  final BillingAccount account;
  final PublishedRate? messages;
  final PublishedRate? storage;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    return DetailSection(
      title: t('Калькулятор расходов', 'Cost calculator'),
      child: messages == null || storage == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (messages != null || storage != null)
                  RateCards(messages: messages, storage: storage),
                Text(
                  t(
                    'Расчёт появится, когда инстанс опубликует обе ставки за завершённый час.',
                    'The estimate will be available when the instance publishes both rates for a completed hour.',
                  ),
                ),
              ],
            )
          : BillingScenario(
              rates: HourlyRates.published(messages!, storage!),
              bonus: account.dailyBonus,
              description: t(
                'Прогноз по ставкам последнего завершённого часа. Ставки могут меняться с нагрузкой. Расчёт не влияет на баланс и настройки.',
                'Estimates use the last completed hour’s rates. Rates can change with load. This calculation leaves your balance and settings unchanged.',
              ),
              warning: (daily) {
                if (daily > account.limit) {
                  return WorkspaceStatusText(
                    label: t(
                      'Прогноз на сутки превышает ваш лимит.',
                      'The daily estimate exceeds your spending limit.',
                    ),
                    tone: WorkspaceStatusTone.warning,
                  );
                }
                if (account.bonusOnly && daily > account.dailyBonus) {
                  return WorkspaceStatusText(
                    label: t(
                      'Дневного бонуса не хватит. Списания с основного баланса отключены.',
                      'The daily bonus won’t cover this usage. Spending from your main balance is off.',
                    ),
                    tone: WorkspaceStatusTone.warning,
                  );
                }
                return null;
              },
            ),
    );
  }
}
