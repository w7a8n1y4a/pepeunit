import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_switch.dart';
import 'controls.dart';
import 'history.dart';
import 'metrics.dart';
import 'spending_chart.dart';
import 'user_calculator.dart';
import 'wallet.dart';

class BalancePanel extends StatefulWidget {
  const BalancePanel({super.key});
  @override
  State<BalancePanel> createState() => _BalancePanelState();
}

class _BalancePanelState extends State<BalancePanel> {
  BillingAccount? _account;
  BigInt? _limit;
  bool _bonusOnly = true;
  bool _busy = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _request();
    });
  }

  Future<void> _request({bool save = false, bool refresh = false}) async {
    if (_busy) return;
    final model = AppScope.of(context);
    final target = model.target;
    final user = target?.userUuid;
    bool active() =>
        mounted && identical(model.target, target) && target?.userUuid == user;
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    try {
      final result = save
          ? await model.updateBilling(bonusOnly: _bonusOnly, limit: _limit!)
          : await model.billingAccount();
      if (!active()) return;
      setState(() {
        _account = result;
        _bonusOnly = result.bonusOnly;
        _limit = result.limit;
        _saved = save;
      });
      if (refresh && result.enabled) await model.refreshBillingRates();
    } catch (error) {
      if (active()) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final portrait = model.portraitOf(model.target?.url ?? '');
    String t(String ru, String en) => localized(language, ru, en);
    final account = _account;
    final enabled = model.billingEnabled && account?.enabled == true;
    final modified =
        account != null &&
        _limit != null &&
        (_limit != account.limit || _bonusOnly != account.bonusOnly);
    final maximum = model.vault.billingUnit.amount(_limit ?? BigInt.zero);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (account != null && (enabled || account.address != null))
          WalletPanel(
            key: ObjectKey(account),
            account: account,
            enabled: enabled && !_busy,
          ),
        DetailSection(
          title: t('Баланс', 'Balance'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (account != null) ...[
                if (!enabled)
                  WorkspaceStatusText(
                    label: t(
                      'Биллинг отключён. Баланс и история сохранены. Списания остановлены, доступен только просмотр.',
                      'Billing is off. Your balances and history are saved. Charges have stopped and this page is read-only.',
                    ),
                    tone: WorkspaceStatusTone.success,
                  )
                else if (account.paused)
                  WorkspaceStatusText(
                    label: account.remaining == BigInt.zero
                        ? t(
                            'UnitIO приостановлены. Суточный лимит исчерпан.',
                            'UnitIO paused. The daily limit has been reached.',
                          )
                        : t(
                            'UnitIO приостановлены. Нет доступных средств.',
                            'UnitIO paused. No spendable funds.',
                          ),
                    tone: WorkspaceStatusTone.warning,
                  ),
                BillingGrid(
                  minWidth: 205,
                  children: [
                    if (enabled)
                      BillingMetric.amount(
                        label: t(
                          'Доступно до 00:00 UTC',
                          'Available until 00:00 UTC',
                        ),
                        icon: Icons.account_balance_wallet_outlined,
                        color: availableColor,
                        wei: account.available,
                      ),
                    BillingMetric.amount(
                      label: t('Бонусный баланс', 'Bonus balance'),
                      icon: Icons.redeem_outlined,
                      color: bonusColor,
                      wei: account.bonus,
                    ),
                    BillingMetric.amount(
                      label: t('Основной баланс', 'Main balance'),
                      icon: Icons.account_balance_outlined,
                      color: mainBalanceColor,
                      wei: account.main,
                    ),
                  ],
                ),
                if (enabled) ...[
                  const SizedBox(height: 2),
                  _DailyLimit(account),
                  const Divider(height: 1, color: workspaceBorder),
                  BillingLine.amount(
                    t(
                      'Бонусы в 00:00 UTC пополняются до',
                      'Daily top-up at 00:00 UTC to',
                    ),
                    account.dailyBonus,
                  ),
                ],
              ],
              if (_error != null) BillingFeedback(failure: _error),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CatalogButton(
                  label: t('Обновить', 'Refresh'),
                  icon: Icons.refresh,
                  onPressed: _busy ? null : () => _request(refresh: true),
                ),
              ),
            ],
          ),
        ),
        if (account != null) ...[
          SpendingChart(key: ValueKey(('chart', account))),
          if (enabled) ...[
            UserCalculator(
              account: account,
              messages: portrait?.messagePrice,
              storage: portrait?.storagePrice,
            ),
            DetailSection(
              title: t('Расход за сутки UTC', 'Daily spending · UTC'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  WorkspaceSwitch(
                    value: _bonusOnly,
                    title: Text(t('Только бонусы', 'Bonus only')),
                    subtitle: Text(
                      t(
                        'Если выключить, после бонусов будут списываться средства с основного баланса.',
                        'When off, spending continues from your main balance after the bonus runs out.',
                      ),
                    ),
                    contentPadding: EdgeInsets.zero,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() {
                            _bonusOnly = value;
                            _saved = false;
                          }),
                  ),
                  Text(
                    t(
                      'Если цена сообщений или хранения вырастет либо ежедневный бонус уменьшится, списания с основного баланса потребуется разрешить заново.',
                      'If base rates rise or the daily bonus falls, you will need to allow main balance spending again.',
                    ),
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                  AmountField(
                    t(
                      'Общий лимит для обоих балансов',
                      'Combined limit for both balances',
                    ),
                    key: ObjectKey(account),
                    initial: account.limit,
                    enabled: !_busy,
                    onChanged: (value) => setState(() {
                      _limit = value;
                      _saved = false;
                    }),
                  ),
                  Text(
                    t(
                      'Нулевой лимит останавливает UnitIO при включённом биллинге. Пополнение и смена режима не сбрасывают расход.',
                      'A zero limit pauses UnitIO when billing is active. Deposits and mode changes do not reset spending.',
                    ),
                  ),
                  BillingConfirm(
                    label: t('Сохранить', 'Save'),
                    busy: _busy,
                    description: _bonusOnly
                        ? t(
                            'Тратить только бонусы до $maximum за сутки?',
                            'Spend only bonuses up to $maximum a day?',
                          )
                        : t(
                            'Разрешить расход с основного баланса после бонусов в пределах общего лимита $maximum за сутки?',
                            'Allow spending from your main balance after bonuses within the daily total of $maximum?',
                          ),
                    onConfirm: _busy || !modified
                        ? null
                        : () => _request(save: true),
                  ),
                  if (_saved)
                    BillingFeedback(
                      success: t('Условия сохранены', 'Preferences saved'),
                    ),
                ],
              ),
            ),
          ],
          BillingHistory(key: ValueKey(('history', account))),
        ],
      ],
    );
  }
}

class _DailyLimit extends StatelessWidget {
  const _DailyLimit(this.account);
  final BillingAccount account;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final used = account.spent == BigInt.zero
        ? 0.0
        : account.limit == BigInt.zero
        ? 1.0
        : (account.spent / account.limit).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        BillingLine.amount(t('Суточный лимит', 'Daily limit'), account.limit),
        LinearProgressIndicator(
          value: used,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          color: spendingColor,
          backgroundColor: workspaceBorder,
          semanticsLabel: t('Потрачено за сутки', 'Daily limit used'),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 6,
          spacing: 12,
          children: [
            BillingLine.amount(
              t('Потрачено сегодня', 'Spent today'),
              account.spent,
            ),
            BillingLine.amount(
              t('Остаток лимита', 'Remaining limit'),
              account.remaining,
            ),
          ],
        ),
      ],
    );
  }
}
