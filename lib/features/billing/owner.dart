import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/calculator.dart';
import '../../billing/settings.dart';
import '../../instances/settings_catalog.dart';
import '../../locale/languages.dart';
import '../account/identifier_card.dart';
import '../network/instance_sections.dart';
import '../network/instance_setting_button.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_switch.dart';
import 'calculator.dart';
import 'controls.dart';
import 'owner_resources.dart';
import 'rpc_endpoints.dart';
import 'wallet_guide.dart';

class OwnerBilling extends StatefulWidget {
  const OwnerBilling({
    required this.settings,
    this.active = true,
    required this.tab,
    required this.refreshRevision,
    super.key,
  });
  final Map<String, Object?> settings;
  final bool active;
  final MonetizationTab tab;
  final int refreshRevision;
  @override
  State<OwnerBilling> createState() => _OwnerBillingState();
}

class _OwnerBillingState extends State<OwnerBilling> {
  late BillingDraft _draft;
  bool _showGuide = false;
  bool _editingAddress = false;
  final _fields = <String, TextEditingController>{};
  final _revision = <String, int>{};
  int _previewRequest = 0;
  BillingPreview? _preview;
  Timer? _timer;
  bool _loading = false;
  String? _pending;
  bool _saved = false;
  String? _previewError;
  String? _error;

  @override
  void initState() {
    super.initState();
    _draft = BillingDraft(widget.settings);
    _loadFields();
    _refreshWhenActive();
  }

  void _refreshWhenActive({bool reload = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pending == null) _refresh(reload: reload);
    });
  }

  void _loadFields() {
    void update(String key, String text) {
      if (_draft.patch.containsKey(key)) return;
      final controller = _fields.putIfAbsent(key, TextEditingController.new);
      if (controller.text != text) controller.text = text;
    }

    update(billingAddress, '${_draft.read(billingAddress) ?? ''}');
    for (final field in hardwareFields) {
      update(field.key, field.inputText(_draft.read(field.key)));
    }
  }

  // A settings response replaces the baseline, never edits in other fields.
  void _merge(Map<String, Object?> settings, {String? saved}) {
    final previous = _draft;
    _draft = BillingDraft(settings);
    for (final edit in previous.patch.entries) {
      if (edit.key != saved) _draft.set(edit.key, edit.value);
    }
    for (final key in [billingPrice, billingBonus, billingRpc]) {
      if (_draft.patch.containsKey(key)) continue;
      final before = previous.read(key);
      final after = _draft.read(key);
      final changed = key == billingRpc
          ? key == saved || !listEquals(before as List?, after as List?)
          : before != after;
      if (changed) {
        _revision[key] = (_revision[key] ?? 0) + 1;
      }
    }
    _loadFields();
  }

  @override
  void didUpdateWidget(OwnerBilling oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tab != oldWidget.tab) _showGuide = false;
    if (widget.active != oldWidget.active) {
      _timer?.cancel();
      _previewRequest++;
      _loading = false;
      if (widget.active) _refreshWhenActive();
    } else if (widget.active &&
        oldWidget.refreshRevision != widget.refreshRevision) {
      _refreshWhenActive(reload: true);
    }
    if (!identical(widget.settings, _draft.settings)) _merge(widget.settings);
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
    if (_loading || !widget.active) return;
    final model = AppScope.of(context);
    final target = model.target;
    final request = ++_previewRequest;
    bool current() =>
        mounted &&
        request == _previewRequest &&
        model.target?.signedIn == true &&
        model.target?.ownsInstance == true &&
        model.target?.userUuid == target?.userUuid &&
        model.target?.url == target?.url;
    setState(() {
      _loading = true;
      _previewError = null;
    });
    try {
      final result = await model.billingPreview();
      if (!current()) return;
      if (reload ||
          (_preview?.isCalibrating == true && !result.isCalibrating)) {
        await model.loadSettings();
        if (!current()) return;
      }
      setState(() => _preview = result);
    } catch (error) {
      if (current()) setState(() => _previewError = '$error');
    } finally {
      if (current()) {
        setState(() => _loading = false);
        _timer?.cancel();
        if (_preview?.isCalibrating == true && _previewError == null) {
          _timer = Timer(const Duration(seconds: 8), _refresh);
        }
      }
    }
  }

  Future<void> _save(String key, Object? value) async {
    if (_pending != null || _loading || !widget.active) return;
    final model = AppScope.of(context);
    final session = (model.target?.url, model.target?.userUuid);
    bool current() =>
        mounted &&
        model.target?.ownsInstance == true &&
        model.target?.signedIn == true &&
        (model.target?.url, model.target?.userUuid) == session;
    setState(() {
      _pending = key;
      _error = null;
      _saved = false;
    });
    try {
      await model.patchSettings({key: value});
      if (!current()) return;
      setState(() {
        _merge(model.targetSettings ?? widget.settings, saved: key);
        if (key == billingAddress) _editingAddress = false;
        _saved = true;
      });
      if (key == billingFlag) await _refresh();
    } catch (error) {
      if (current()) setState(() => _error = '$error');
    } finally {
      if (current()) setState(() => _pending = null);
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
    final date = DateTime.tryParse('${widget.settings[calibratedAt]}');
    final active = widget.settings[billingFlag] == true;
    final activationIssue = active
        ? null
        : BillingDraft(widget.settings).issue(language, forActivation: true);
    final calibrating = _preview?.isCalibrating == true;
    final locked = _pending != null || calibrating || !widget.active;
    final resources = widget.tab == MonetizationTab.resources;
    final address = widget.settings[billingAddress] as String?;
    final addressLabel = t('Адрес инстанса', 'Instance address');
    final editingAddress =
        address == null || address.isEmpty || _editingAddress;
    final changedSections = [
      if (_draft.patch.keys.any({billingPrice, billingBonus}.contains))
        MonetizationTab.billing.label(language),
      if (_draft.patch.keys.any({billingAddress, billingRpc}.contains))
        MonetizationTab.wallet.label(language),
      if (_draft.patch.keys.any((key) => key.startsWith('pu_instance_')))
        MonetizationTab.resources.label(language),
    ].join(' · ');

    // The server applies each field independently against its stored values.
    final issues = {
      for (final edit in _draft.patch.entries)
        edit.key: (BillingDraft(
          widget.settings,
        )..set(edit.key, edit.value)).issue(language),
    };
    VoidCallback? submit(String key) =>
        locked ||
            _loading ||
            !_draft.patch.containsKey(key) ||
            issues[key] != null
        ? null
        : () => _save(key, _draft.read(key));

    Widget save(String key) => InstanceSettingButton(
      key: ValueKey('save-$key'),
      hint: 'button-setting-save',
      label: t('Сохранить', 'Save'),
      busy: _pending == key,
      onPressed: submit(key),
    );

    Widget amount(String key, String label) => AmountField(
      label,
      key: ValueKey((key, _revision[key])),
      initial: BigInt.tryParse('${_draft.read(key)}'),
      enabled: !locked,
      trailing: save(key),
      onSubmitted: submit(key),
      onChanged: (value) => _change(() => _draft.set(key, value?.toString())),
    );

    Widget limit(SettingField field) => BillingField(
      field.label(language),
      _fields[field.key]!,
      key: ValueKey('setting-${field.key}'),
      enabled: !locked,
      numeric: field.kind != 'text',
      hint: field.rangeHint(),
      help: field.key == instanceNetworkInterfacesSetting
          ? field.inputHelp(language)
          : null,
      error:
          field.inputIssue(
            _fields[field.key]!.text,
            language,
            stored: widget.settings[field.key],
          ) ??
          issues[field.key],
      trailing: save(field.key),
      onSubmitted: submit(field.key),
      onChanged: (value) => _change(() => _draft.setHardware(field, value)),
    );

    final feedback = [
      if (calibrating)
        WorkspaceStatusText(
          label: t(
            'Идёт калибровка. Работа аппаратов приостановлена.',
            'Calibration in progress. Units are paused.',
          ),
          tone: WorkspaceStatusTone.pending,
        ),
      if (_previewError != null) BillingFeedback(failure: _previewError),
      if (changedSections.isNotEmpty)
        WorkspaceStatusText(
          label: t(
            'Не сохранено · $changedSections',
            'Unsaved changes · $changedSections',
          ),
          tone: WorkspaceStatusTone.pending,
        ),
      if (_error != null || (_saved && changedSections.isEmpty))
        BillingFeedback(
          failure: _error,
          success: t('Изменения сохранены', 'Changes saved'),
        ),
    ];

    final tariff = WorkspaceSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          WorkspaceSwitch(
            title: Text(
              t('Почасовая оплата', 'Hourly billing'),
              style: workspaceTableTitle,
            ),
            dense: true,
            subtitle: date == null
                ? null
                : DefaultTextStyle.merge(
                    style: const TextStyle(
                      color: workspaceSecondary,
                      fontSize: 14,
                    ),
                    child: Wrap(
                      spacing: 10,
                      children: [
                        Text(
                          t(
                            'Q · ${current.ops} оп/с',
                            'Q · ${current.ops} ops/s',
                          ),
                        ),
                        Text(billingDate(date)),
                      ],
                    ),
                  ),
            contentPadding: EdgeInsets.zero,
            value: active,
            onChanged: locked || _loading || activationIssue != null
                ? null
                : (value) => _save(billingFlag, value),
          ),
          if (activationIssue != null)
            WorkspaceStatusText(
              label: activationIssue,
              tone: WorkspaceStatusTone.warning,
            )
          else if (!active && changedSections.isNotEmpty)
            Text(
              t(
                'При включении вступит в силу сохранённый тариф.',
                'Enabling billing uses the saved rates.',
              ),
              style: const TextStyle(color: workspaceSecondary),
            ),
          const Divider(height: 1, color: workspaceBorder),
          BillingGrid(
            children: [
              amount(
                billingPrice,
                t('P · Цена 1% за сутки', 'P · Daily 1% price'),
              ),
              amount(billingBonus, t('F · Суточный бонус', 'F · Daily bonus')),
            ],
          ),
          Text(
            t(
              'Пополнение до F для всех пользователей в 00:00 UTC.',
              'At 00:00 UTC every user’s bonus is topped up to F.',
            ),
            style: const TextStyle(color: workspaceSecondary, fontSize: 13),
          ),
          for (final issue in {
            issues[billingPrice],
            issues[billingBonus],
          }.nonNulls)
            WorkspaceStatusText(
              label: issue,
              tone: WorkspaceStatusTone.warning,
            ),
          ...feedback,
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Visibility(
          visible: widget.tab == MonetizationTab.billing,
          maintainState: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              tariff,
              BillingCalculator(
                active: active,
                current: current,
                proposed: _draft.plan,
                preview:
                    _preview ??
                    const BillingPreview(
                      samples: [],
                      hours: [],
                      isCalibrating: false,
                    ),
              ),
            ],
          ),
        ),
        if (widget.tab == MonetizationTab.wallet)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              DetailSection(
                title: 'Ethereum Mainnet',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    CatalogButton(
                      label: t('Инструкция', 'Guide'),
                      icon: Icons.help_outline,
                      iconOnly: true,
                      hint: 'wallet-guide',
                      selected: _showGuide,
                      onPressed: () => setState(() => _showGuide = !_showGuide),
                    ),
                    if (address != null && address.isNotEmpty)
                      CatalogButton(
                        label: editingAddress
                            ? t(
                                'Отменить изменение адреса',
                                'Cancel address change',
                              )
                            : t('Изменить адрес', 'Edit address'),
                        icon: editingAddress
                            ? Icons.close
                            : Icons.edit_outlined,
                        iconOnly: true,
                        hint: 'billing-wallet',
                        onPressed: locked
                            ? null
                            : () => _change(() {
                                if (editingAddress) {
                                  _draft.set(billingAddress, address);
                                  _fields[billingAddress]!.text = address;
                                }
                                _editingAddress = !editingAddress;
                              }),
                      ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    if (!editingAddress)
                      IdentifierCard(
                        label: addressLabel,
                        value: address,
                        kind: IdentifierKind.recipient,
                      )
                    else
                      BillingField(
                        addressLabel,
                        _fields[billingAddress]!,
                        enabled: !locked,
                        hint: '0x…',
                        error: issues[billingAddress],
                        trailing: save(billingAddress),
                        onSubmitted: submit(billingAddress),
                        onChanged: (value) => _change(() {
                          _editingAddress = true;
                          final next = value.trim();
                          _draft.set(
                            billingAddress,
                            next.isEmpty ? null : next,
                          );
                        }),
                      ),
                    if (_showGuide) const WalletGuideLink(WalletGuide.instance),
                  ],
                ),
              ),
              WorkspaceSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: RpcEndpoints(
                  key: ValueKey((billingRpc, _revision[billingRpc])),
                  initial: (_draft.read(billingRpc) as List).cast<String>(),
                  enabled: !locked,
                  onChanged: (urls) =>
                      _change(() => _draft.set(billingRpc, urls)),
                  save: save(billingRpc),
                  error: issues[billingRpc],
                ),
              ),
              ...feedback,
            ],
          ),
        if (resources)
          OwnerResources(
            draft: _draft,
            samples: _preview?.samples ?? const [],
            field: limit,
            feedback: feedback,
          ),
      ],
    );
  }
}
