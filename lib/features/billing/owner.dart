import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/calculator.dart';
import '../../billing/settings.dart';
import '../../instances/settings_catalog.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_switch.dart';
import 'calculator.dart';
import 'controls.dart';
import 'rpc_endpoints.dart';
import 'wallet_guide.dart';

class OwnerBilling extends StatefulWidget {
  const OwnerBilling({required this.settings, this.onCalibration, super.key});
  final Map<String, Object?> settings;
  final VoidCallback? onCalibration;
  @override
  State<OwnerBilling> createState() => _OwnerBillingState();
}

class _OwnerBillingState extends State<OwnerBilling> {
  late BillingDraft _draft;
  final _fields = <String, TextEditingController>{};
  int _revision = 0;
  BillingPreview? _preview;
  Timer? _timer;
  bool _loading = false;
  bool _busy = false;
  bool _saved = false;
  String? _previewError;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reset();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  void _reset() {
    _revision++;
    _draft = BillingDraft(widget.settings);
    _fields.putIfAbsent(billingAddress, TextEditingController.new).text =
        '${widget.settings[billingAddress] ?? ''}';
    for (final field in hardwareFields) {
      _fields.putIfAbsent(field.key, TextEditingController.new).text = field
          .inputText(widget.settings[field.key]);
    }
  }

  @override
  void didUpdateWidget(OwnerBilling oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.settings, widget.settings)) {
      if (_busy || _draft.patch.isEmpty) {
        _reset();
      } else {
        _draft = BillingDraft(widget.settings)..patch.addAll(_draft.patch);
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _refresh({bool reload = false}) async {
    if (_loading) return;
    final model = AppScope.of(context);
    setState(() {
      _loading = true;
      _previewError = null;
    });
    try {
      final result = await model.billingPreview();
      if (!mounted) return;
      if (reload ||
          (_preview?.isCalibrating == true && !result.isCalibrating)) {
        await model.loadSettings();
        if (!mounted) return;
      }
      setState(() => _preview = result);
    } catch (error) {
      if (mounted) setState(() => _previewError = '$error');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _timer?.cancel();
        if (_preview?.isCalibrating == true && _previewError == null) {
          _timer = Timer(const Duration(seconds: 8), _refresh);
        }
      }
    }
  }

  Future<void> _apply() async {
    if (_busy) return;
    final model = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    try {
      await model.patchSettings({..._draft.patch});
      if (!mounted) return;
      setState(() {
        _draft = BillingDraft(model.targetSettings ?? widget.settings);
        _saved = true;
      });
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _change(void Function() change) => setState(() {
    _saved = false;
    _error = null;
    change();
  });

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final current = BillingPlan.fromSettings(widget.settings);
    final proposed = _draft.plan;
    final date = DateTime.tryParse('${widget.settings[calibratedAt]}');
    final issue = _draft.issue(language);
    final active = widget.settings[billingFlag] == true;
    final activationIssue = _draft.enabled
        ? null
        : issue ?? _draft.issue(language, forActivation: true);
    final confirmation = switch ((active, _draft.enabled)) {
      (false, true) => t(
        'Включить биллинг для всех пользователей? Учёт расходов начнётся со следующего полного часа UTC.',
        'Enable billing for all users? Usage will be metered from the next full UTC hour.',
      ),
      (true, false) => t(
        'Отключить биллинг для всех пользователей? Балансы, привязанные кошельки и история сохранятся.',
        'Disable billing for all users? Balances, linked wallets and history will be preserved.',
      ),
      (false, false) => t(
        'Сохранить настройки? Биллинг останется выключенным.',
        'Save these settings? Billing will stay off.',
      ),
      (true, true) => t(
        'Применить изменения для всего инстанса? За текущий час действуют зафиксированные в начале часа ставки.',
        'Apply these settings to the whole instance? The current hour uses rates fixed at its start.',
      ),
    };
    final calibrating = _preview?.isCalibrating == true;
    final locked = _busy || calibrating;
    final changed = _draft.patch.isNotEmpty;

    Widget amount(String key, String label) => AmountField(
      label,
      key: ValueKey((key, widget.settings[key])),
      initial: BigInt.parse('${widget.settings[key]}'),
      enabled: !locked,
      onChanged: (value) => _change(() => _draft.set(key, value?.toString())),
    );

    Widget term(String letter, String meaning) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        SizedBox(
          width: 20,
          child: Text(
            letter,
            style: workspaceTableTitle.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            meaning,
            style: const TextStyle(color: workspaceSecondary),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        DetailSection(
          title: t('Лимиты и монетизация', 'Limits and billing'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Column(
                spacing: 5,
                children: [
                  term(
                    'P',
                    t(
                      'Базовая цена 1% ресурса за сутки.',
                      'Base price for 1% of a resource per day.',
                    ),
                  ),
                  term(
                    'K',
                    t(
                      'Множитель нагрузки. До 70% он равен ×1, при 90% достигает ×32.',
                      'The load multiplier stays at ×1 up to 70% load and reaches ×32 at 90%.',
                    ),
                  ),
                  term(
                    'F',
                    t(
                      'Каждый день в 00:00 UTC инстанс пополняет бонусный баланс всех пользователей до F. Больший остаток сохраняется.',
                      'At 00:00 UTC each day the instance tops up every user’s bonus balance to F. Higher balances stay intact.',
                    ),
                  ),
                ],
              ),
              const Divider(height: 1, color: workspaceBorder),
              WorkspaceSwitch(
                title: Text(t('Биллинг', 'Billing')),
                subtitle: Text(
                  _draft.enabled
                      ? t(
                          'Каждый час списываем за сообщения и хранение. Сначала расходуются бонусы.',
                          'Messages and storage are charged hourly, using bonuses first.',
                        )
                      : active
                      ? t(
                          'Списания остановятся после сохранения.',
                          'Charges will stop when you save.',
                        )
                      : t(
                          'Можно настроить и сохранить тариф без включения списаний.',
                          'You can configure and save the rates without enabling charges.',
                        ),
                ),
                contentPadding: EdgeInsets.zero,
                value: _draft.enabled,
                onChanged: locked || _loading || activationIssue != null
                    ? null
                    : (value) => _change(() => _draft.set(billingFlag, value)),
              ),
              if (activationIssue != null && issue == null)
                WorkspaceStatusText(
                  label: activationIssue,
                  tone: WorkspaceStatusTone.warning,
                ),
              BillingGrid(
                children: [
                  amount(
                    billingPrice,
                    t('P · Цена 1% за сутки', 'P · Daily 1% price'),
                  ),
                  amount(billingBonus, t('F · Пополнять до', 'F · Top up to')),
                ],
              ),
              BillingField(
                t(
                  'Адрес инстанса в Ethereum Mainnet',
                  'Instance address on Ethereum Mainnet',
                ),
                _fields[billingAddress]!,
                enabled: !locked,
                hint: '0x…',
                onChanged: (value) => _change(() {
                  final address = value.trim();
                  _draft.set(billingAddress, address.isEmpty ? null : address);
                }),
              ),
              const WalletGuideLink(WalletGuide.instance),
              RpcEndpoints(
                key: ValueKey((billingRpc, _revision)),
                initial: (widget.settings[billingRpc] as List).cast<String>(),
                enabled: !locked,
                onChanged: (urls) =>
                    _change(() => _draft.set(billingRpc, urls)),
              ),
            ],
          ),
        ),
        DetailSection(
          title: t('Ресурсы инстанса', 'Instance resources'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                t(
                  'Разделите место на диске между базами. 1 ГиБ = 1024 МиБ.',
                  'Split disk space between the databases. 1 GiB = 1024 MiB.',
                ),
              ),
              BillingGrid(
                children: [
                  for (final field in hardwareFields)
                    BillingField(
                      field.label(language),
                      _fields[field.key]!,
                      key: ValueKey('setting-${field.key}'),
                      enabled: !locked,
                      numeric: field.kind != 'text',
                      hint: field.rangeHint(),
                      help: field.key == instanceNetworkInterfacesSetting
                          ? field.inputHelp(language)
                          : null,
                      error: field.inputIssue(
                        _fields[field.key]!.text,
                        language,
                        stored: widget.settings[field.key],
                      ),
                      onChanged: (value) =>
                          _change(() => _draft.setHardware(field, value)),
                    ),
                ],
              ),
              if (calibrating)
                WorkspaceStatusText(
                  label: t(
                    'Идёт калибровка. Работа аппаратов приостановлена.',
                    'Calibration in progress. Units are paused.',
                  ),
                  tone: WorkspaceStatusTone.pending,
                ),
              if (_previewError != null)
                BillingFeedback(failure: _previewError),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (date != null ||
                      widget.settings['pu_ff_datapipe_enable'] != false)
                    Text(
                      date == null
                          ? t(
                              'Калибровка измеряет производительность с сохранёнными лимитами.',
                              'Calibration measures throughput using the saved limits.',
                            )
                          : t(
                              'Производительность · ${current.ops} операций/с · ${billingDate(date)}',
                              'Throughput · ${current.ops} operations/s · ${billingDate(date)}',
                            ),
                    ),
                  if (widget.onCalibration != null &&
                      widget.settings['pu_ff_datapipe_enable'] != false)
                    if (changed)
                      BillingConfirm(
                        label: t('Открыть калибровку', 'Open calibration'),
                        description: t(
                          'Несохранённые изменения будут потеряны. Перейти к калибровке?',
                          'Unsaved changes will be lost. Open calibration?',
                        ),
                        onConfirm: _busy ? null : widget.onCalibration,
                      )
                    else
                      CatalogButton(
                        label: t('Открыть калибровку', 'Open calibration'),
                        icon: Icons.speed,
                        onPressed: _busy ? null : widget.onCalibration,
                      ),
                  CatalogButton(
                    label: t('Обновить данные', 'Refresh data'),
                    icon: Icons.refresh,
                    busy: _loading,
                    onPressed: _loading || _busy
                        ? null
                        : () => _refresh(reload: true),
                  ),
                ],
              ),
              const Divider(height: 1, color: workspaceBorder),
              if (issue != null)
                WorkspaceStatusText(
                  label: issue,
                  tone: WorkspaceStatusTone.warning,
                ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (_error != null || _saved)
                    BillingFeedback(
                      failure: _error,
                      success: t('Изменения сохранены', 'Changes saved'),
                    )
                  else
                    Text(
                      changed
                          ? t('Есть несохранённые изменения', 'Unsaved changes')
                          : t('Нет изменений', 'No changes'),
                      style: const TextStyle(color: workspaceSecondary),
                    ),
                  BillingConfirm(
                    label: t('Сохранить настройки', 'Save settings'),
                    icon: Icons.save_outlined,
                    description: confirmation,
                    busy: _busy,
                    onConfirm: locked || _loading || !changed || issue != null
                        ? null
                        : _apply,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_draft.patch.containsKey(instanceNetworkInterfacesSetting) ||
            _draft.patch.containsKey('pu_instance_network_traffic_reset_day'))
          Text(
            t(
              'Прогноз использует текущие замеры трафика. Изменения интерфейсов и начала периода отразятся после новых замеров.',
              'The forecast uses current traffic samples. New interfaces or a reset day change take effect with new measurements.',
            ),
          ),
        BillingCalculator(
          active: active,
          current: current,
          proposed: proposed,
          preview:
              _preview ??
              const BillingPreview(
                samples: [],
                hours: [],
                isCalibrating: false,
              ),
        ),
      ],
    );
  }
}
