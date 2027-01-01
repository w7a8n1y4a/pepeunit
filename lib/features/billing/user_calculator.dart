import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'metrics.dart';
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
    final published = messages != null && storage != null;
    final messagePrice = published ? messages : account.baseMessagePrice;
    final storagePrice = published ? storage : account.baseStoragePrice;
    if (messagePrice == null || storagePrice == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          DetailSection(
            title: t('Калькулятор расходов', 'Cost calculator'),
            child: Text(
              t(
                'Расчёт появится, когда инстанс опубликует обе ставки за завершённый час.',
                'The estimate will be available when the instance publishes both rates for a completed hour.',
              ),
            ),
          ),
          if (messages != null || storage != null)
            BillingRatesStrip(
              id: 'billing-rates',
              messages: messages,
              storage: storage,
            ),
        ],
      );
    }
    return BillingScenario(
      status: published
          ? t('Последний полный час', 'Last full hour')
          : t('Базовые ставки · ×1', 'Base rates · ×1'),
      explanation: published
          ? t(
              'Ставки зависят от нагрузки. Прогноз использует последний расчёт инстанса.',
              'Rates vary with load. This estimate uses the latest settled hour.',
            )
          : t(
              'До публикации ставок за первый полный час используем базовые цены без надбавки за нагрузку.',
              'Until the first full hour is published, this estimate uses base rates without a load surcharge.',
            ),
      rates: HourlyRates.published(messagePrice, storagePrice),
      bonus: account.dailyBonus,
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
    );
  }
}
