import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../billing/amounts.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import 'controls.dart';
import 'metrics.dart';

class BillingHistory extends StatefulWidget {
  const BillingHistory({super.key});
  @override
  State<BillingHistory> createState() => _BillingHistoryState();
}

class _BillingHistoryState extends State<BillingHistory> {
  var _deposits = false;
  int _offset = 0;
  bool _loading = false;
  String? _error;
  List<BillingDebit> _hours = [];
  List<BillingDeposit> _receipts = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(0);
    });
  }

  Future<void> _load(int offset, {bool? deposits}) async {
    if (_loading) return;
    final model = AppScope.of(context);
    final limit = model.cappedLimit(10);
    setState(() {
      _loading = true;
      _error = null;
      _offset = offset;
      _deposits = deposits ?? _deposits;
      _hours = [];
      _receipts = [];
    });
    try {
      if (_deposits) {
        final rows = await model.billingDeposits(offset, limit);
        if (mounted) setState(() => _receipts = rows);
      } else {
        final rows = await model.billingDebits(offset, limit);
        if (mounted) setState(() => _hours = rows);
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final unit = model.vault.billingUnit;
    String t(String ru, String en) => localized(language, ru, en);
    final limit = model.cappedLimit(10);
    final length = _deposits ? _receipts.length : _hours.length;
    return DetailSection(
      title: t('История операций', 'Transactions'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (deposits, label) in [
                (false, t('Списания', 'Debits')),
                (true, t('Пополнения', 'Deposits')),
              ])
                CatalogButton(
                  label: label,
                  selected: _deposits == deposits,
                  onPressed: _loading
                      ? null
                      : () => _load(0, deposits: deposits),
                ),
            ],
          ),
          if (_loading)
            const LinearProgressIndicator()
          else if (_error != null)
            BillingFeedback(failure: _error)
          else if (length == 0)
            Text(t('Нет операций', 'No transactions')),
          for (final debit in _hours)
            ExpansionTile(
              key: ValueKey(debit.hour),
              tilePadding: EdgeInsets.zero,
              title: Text(billingDate(debit.hour)),
              subtitle: Text(
                debit.bonus + debit.main == BigInt.zero
                    ? unit.amount(BigInt.zero)
                    : '− ${displayAmount(debit.bonus + debit.main, unit)}',
                style: const TextStyle(color: spendingColor),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BillingLine(
                  t('Списано', 'Debited'),
                  unit.amount(debit.bonus + debit.main),
                ),
                BillingLine(
                  t('Сообщения с учётом веса', 'Weighted messages'),
                  '${debit.messages}',
                ),
                BillingLine(
                  t('Хранение, МиБ', 'Storage, MiB'),
                  SizeUnit.mib.format(debit.bytes),
                ),
                BillingLine(
                  t('До ограничений', 'Before limits'),
                  unit.amount(debit.calculated),
                ),
                BillingLine(
                  t('Лимит за сутки', 'Daily limit'),
                  unit.amount(debit.limit),
                ),
                BillingLine(
                  t('С бонусного', 'Bonus debit'),
                  unit.amount(debit.bonus),
                ),
                BillingLine(
                  t('С основного', 'Main debit'),
                  unit.amount(debit.main),
                ),
              ],
            ),
          for (final deposit in _receipts)
            ExpansionTile(
              key: ValueKey((deposit.chain, deposit.hash)),
              tilePadding: EdgeInsets.zero,
              title: Text(billingDate(deposit.confirmed)),
              subtitle: Text(
                '+ ${displayAmount(deposit.amount, unit)}',
                style: const TextStyle(color: availableColor),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BillingLine(
                  t('Зачислено', 'Deposited'),
                  unit.amount(deposit.amount),
                ),
                BillingLine(
                  t('Хеш транзакции', 'Transaction hash'),
                  deposit.hash,
                ),
                BillingLine(t('Отправитель', 'From'), deposit.sender),
                BillingLine(t('Получатель', 'To'), deposit.recipient),
                BillingLine(t('Сеть', 'Chain ID'), deposit.chain),
                BillingLine(t('Номер блока', 'Block number'), deposit.block),
                BillingLine(t('Хеш блока', 'Block hash'), deposit.blockHash),
              ],
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_offset > 0)
                CatalogButton(
                  label: t('Назад', 'Previous'),
                  onPressed: _loading
                      ? null
                      : () => _load((_offset - limit).clamp(0, _offset)),
                ),
              if (length >= limit)
                CatalogButton(
                  label: t('Дальше', 'Next'),
                  onPressed: _loading ? null : () => _load(_offset + limit),
                ),
              if (_error != null)
                CatalogButton(
                  label: t('Повторить', 'Retry'),
                  onPressed: () => _load(_offset),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
