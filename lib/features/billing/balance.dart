import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../billing/amounts.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/detail_tabs.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_switch.dart';
import 'controls.dart';
import 'history.dart';
import 'metrics.dart';
import 'spending_chart.dart';
import 'tabs.dart';
import 'user_calculator.dart';
import 'wallet.dart';

enum WalletTab {
  balance('Баланс', 'Balance', Icons.account_balance_outlined),
  manage('Управление', 'Manage', Icons.account_balance_wallet_outlined),
  limit('Лимит', 'Limit', Icons.tune),
  calculator('Калькулятор', 'Calculator', Icons.calculate_outlined),
  chart('График', 'Chart', Icons.bar_chart),
  history('История', 'History', Icons.history);

  const WalletTab(this.ru, this.en, this.icon);
  final String ru;
  final String en;
  final IconData icon;
}

class BalancePanel extends StatefulWidget {
  const BalancePanel({super.key});
  @override
  State<BalancePanel> createState() => _BalancePanelState();
}

class _BalancePanelState extends State<BalancePanel> {
  WalletTab _tab = WalletTab.balance;
  final _visited = <WalletTab>{};
  int _revision = 0;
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final latest = AppScope.of(context).currentBillingAccount;
    if (latest == null || latest == _account) return;
    if (latest.limit != _account?.limit ||
        latest.bonusOnly != _account?.bonusOnly) {
      _bonusOnly = latest.bonusOnly;
      _limit = latest.limit;
      _saved = false;
    }
    _account = latest;
  }

  void _select(WalletTab value) {
    if (_tab == value) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _visited.add(value);
      _tab = value;
    });
  }

  Future<void> _request({bool save = false, bool refresh = false}) async {
    if (_busy) return;
    final model = AppScope.of(context);
    final target = model.target;
    final user = target?.userUuid;
    final token = target?.token;
    bool active() =>
        mounted &&
        identical(model.target, target) &&
        target?.userUuid == user &&
        target?.token == token;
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
        if (refresh) _revision++;
        if (save) {
          _account = result;
          _bonusOnly = result.bonusOnly;
          _limit = result.limit;
          _saved = true;
        }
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
    final target = model.target;
    if (target == null || !model.balanceVisible) return const SizedBox.shrink();
    final portrait = model.portraitOf(target.url);
    String t(String ru, String en) => localized(language, ru, en);
    final account = _account;
    final enabled = model.billingEnabled && account?.enabled == true;
    final tabs = [
      WalletTab.balance,
      if (enabled || account?.address != null) WalletTab.manage,
      if (enabled) ...[WalletTab.limit, WalletTab.calculator],
      WalletTab.chart,
      WalletTab.history,
    ];
    final tab = tabs.contains(_tab) ? _tab : WalletTab.balance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        LayoutBuilder(
          builder: (context, bounds) => Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  instanceHost(target.url),
                  key: const ValueKey('profile-instance'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (tab != WalletTab.history)
                CatalogButton(
                  label: t('Обновить', 'Refresh'),
                  icon: Icons.refresh,
                  iconOnly:
                      bounds.maxWidth < 340 * workspaceLabelScale(context),
                  hint: 'wallet-refresh',
                  onPressed: _busy ? null : () => _request(refresh: true),
                ),
            ],
          ),
        ),
        if (_busy) const LinearProgressIndicator(minHeight: 2),
        if (_error != null) BillingFeedback(failure: _error),
        if (account != null) ...[
          BillingTabs<WalletTab>(
            label: t('Раздел кошелька', 'Wallet section'),
            value: tab,
            tabs: [
              for (final item in tabs)
                DetailTab(
                  value: item,
                  label: t(item.ru, item.en),
                  icon: item.icon,
                  hint: 'wallet-tab-${item.name}',
                ),
            ],
            onChanged: _busy ? null : _select,
          ),
          if (!enabled)
            WorkspaceStatusText(
              label: t(
                'Биллинг отключён. Баланс и история доступны для просмотра.',
                'Billing is off. Balances and history are read-only.',
              ),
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

          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (tab == WalletTab.balance)
                _BalanceOverview(account: account, enabled: enabled),
              if (tab == WalletTab.chart)
                SpendingChart(key: ValueKey(_revision)),
              if (tab == WalletTab.history) const BillingHistory(),
              for (final form in tabs.where(_visited.contains))
                if (form == WalletTab.manage ||
                    form == WalletTab.limit ||
                    form == WalletTab.calculator)
                  Visibility(
                    key: ValueKey(('wallet-form', form)),
                    visible: form == tab,
                    maintainState: true,
                    child: switch (form) {
                      WalletTab.manage => WalletPanel(
                        account: account,
                        enabled: enabled && !_busy,
                      ),
                      WalletTab.limit => _settings(account, language),
                      WalletTab.calculator => UserCalculator(
                        account: account,
                        messages: portrait?.messagePrice,
                        storage: portrait?.storagePrice,
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _settings(BillingAccount account, String language) {
    String t(String ru, String en) => localized(language, ru, en);
    final modified =
        _limit != null &&
        (_limit != account.limit || _bonusOnly != account.bonusOnly);
    final limit = _limit;
    final maximum = AppScope.of(context).vault.billingUnit
        .amount(limit ?? BigInt.zero);
    final outOfLimit = limit != null && limit <= account.spent;
    final outOfBonus = _bonusOnly && account.bonus <= BigInt.zero;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _DailyLimit(
          spent: account.spent,
          limit: limit ?? account.limit,
          preview: limit != null && limit != account.limit,
        ),
        DetailSection(
          title: t('Настройки списаний', 'Spending preferences'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              AmountField(
                t(
                  'Лимит для обоих балансов · UTC',
                  'Limit for both balances · UTC',
                ),
                key: ValueKey((account.limit, account.bonusOnly)),
                initial: account.limit,
                enabled: !_busy,
                onChanged: (value) => setState(() {
                  _limit = value;
                  _saved = false;
                }),
              ),
              HintTarget(
                id: 'wallet-tab-limit',
                title: t('Только бонусы', 'Bonus only'),
                color: bonusColor,
                child: WorkspaceSwitch(
                  value: _bonusOnly,
                  title: Text(t('Только бонусы', 'Bonus only')),
                  subtitle: Text(
                    _bonusOnly
                        ? t(
                            'Основной баланс защищён.',
                            'Main balance protected.',
                          )
                        : t(
                            'После бонусов — основной баланс.',
                            'Main balance after bonuses.',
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
              ),
              if (!_bonusOnly)
                Text(
                  t(
                    'При росте тарифов или снижении бонуса потребуется новое разрешение.',
                    'If rates rise or the daily bonus falls, you’ll need to allow this again.',
                  ),
                  style: const TextStyle(color: workspaceSecondary),
                ),
              if (modified && (outOfLimit || outOfBonus))
                WorkspaceStatusText(
                  label: outOfLimit
                      ? t(
                          'При таком лимите UnitIO приостановятся.',
                          'This limit will pause UnitIO.',
                        )
                      : t(
                          'Нет доступных бонусов. UnitIO приостановятся.',
                          'No bonuses left. UnitIO will pause.',
                        ),
                  tone: WorkspaceStatusTone.warning,
                  live: true,
                ),
              BillingConfirm(
                label: t('Сохранить', 'Save'),
                icon: Icons.check,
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
    );
  }
}

class _BalanceOverview extends StatelessWidget {
  const _BalanceOverview({required this.account, required this.enabled});
  final BillingAccount account;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        BalanceCards(account, showAvailable: enabled),
        if (enabled) ...[
          _DailyLimit(spent: account.spent, limit: account.limit),
          DetailSection(
            title: t('Условия списаний', 'Spending rules'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                BillingLine(
                  t('Режим', 'Mode'),
                  account.bonusOnly
                      ? t('Только бонусы', 'Bonus only')
                      : t('Бонусы, затем основной', 'Bonus, then main'),
                ),
                BillingLine.amount(
                  t('Бонусы в 00:00 UTC до', 'Bonus at 00:00 UTC up to'),
                  account.dailyBonus,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class BalanceCards extends StatelessWidget {
  const BalanceCards(this.account, {this.showAvailable = false, super.key});
  final BillingAccount account;
  final bool showAvailable;

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    String t(String ru, String en) => localized(vault.language, ru, en);
    final unit = vault.billingUnit;
    return WorkspaceStatisticsStrip(
      id: 'wallet',
      fillLastRow: true,
      tiles: [
        amountTile(
          id: 'bonus',
          label: t('Бонусный баланс', 'Bonus balance'),
          unit: unit,
          color: bonusColor,
          wei: account.bonus,
        ),
        amountTile(
          id: 'main',
          label: t('Основной баланс', 'Main balance'),
          unit: unit,
          color: mainBalanceColor,
          wei: account.main,
        ),
        if (showAvailable)
          amountTile(
            id: 'available',
            label: t('Доступно сегодня', 'Available today'),
            unit: unit,
            color: availableColor,
            wei: account.available,
          ),
      ],
    );
  }
}

class _DailyLimit extends StatelessWidget {
  const _DailyLimit({
    required this.spent,
    required this.limit,
    this.preview = false,
  });
  final BigInt spent;
  final BigInt limit;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final used = spent == BigInt.zero
        ? 0.0
        : limit == BigInt.zero
        ? 1.0
        : (spent / limit).clamp(0.0, 1.0);
    final title = preview
        ? t('Новый лимит', 'New limit')
        : t('Суточный лимит', 'Daily limit');
    return DetailSection(
      title: t('Расход за сутки · UTC', 'Daily spending · UTC'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          HintTarget(
            id: 'wallet-tab-limit',
            title: title,
            color: spendingColor,
            child: BillingLine.amount(title, limit),
          ),
          LinearProgressIndicator(
            value: used,
            color: spendingColor,
            backgroundColor: workspaceBorder,
            semanticsLabel: t('Потрачено за сутки', 'Daily limit used'),
          ),
          BillingLine.amount(t('Потрачено', 'Spent'), spent),
          BillingLine.amount(
            t('Остаток лимита', 'Remaining limit'),
            positivePart(limit - spent),
          ),
        ],
      ),
    );
  }
}
