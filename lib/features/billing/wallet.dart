import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../billing/amounts.dart';
import '../../locale/failure.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../account/identifier_card.dart';
import '../secret_visibility.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'wallet_guide.dart';

class WalletPanel extends StatefulWidget {
  const WalletPanel({required this.account, required this.enabled, super.key});
  final BillingAccount account;
  final bool enabled;
  @override
  State<WalletPanel> createState() => _WalletPanelState();
}

enum _WalletAction { deposit, edit }

class _WalletPanelState extends State<WalletPanel> {
  final _address = TextEditingController();
  final _signature = TextEditingController();
  WalletChallenge? _challenge;
  WalletBinding? _binding;
  String? get _current => _binding?.address ?? widget.account.address;
  _WalletAction? _action;

  void _resetForm(bool editing) {
    _action = editing ? _WalletAction.edit : null;
    _address.clear();
    _signature.clear();
    _challenge = null;
    _error = null;
  }

  String? _error;
  bool _busy = false;

  @override
  void didUpdateWidget(WalletPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.account.enabled != widget.account.enabled ||
        oldWidget.account.address != widget.account.address ||
        oldWidget.account.boundAt != widget.account.boundAt;
    if (!changed) return;
    if (!widget.account.enabled ||
        _binding?.address != widget.account.address ||
        _binding?.boundAt != widget.account.boundAt) {
      _binding = null;
    }
    _resetForm(false);
  }

  @override
  void dispose() {
    _address.dispose();
    _signature.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool bind}) async {
    if (_busy) return;
    final model = AppScope.of(context);
    final target = model.target;
    final user = target?.userUuid;
    final token = target?.token;
    final previous = _current;
    bool active() =>
        mounted &&
        model.billingEnabled &&
        widget.account.enabled &&
        _action == _WalletAction.edit &&
        identical(model.target, target) &&
        target?.userUuid == user &&
        target?.token == token &&
        previous == _current;
    final address = _address.text.trim();
    final signature = _signature.text.trim();
    setState(() {
      _busy = true;
      _error = null;
      _signature.clear();
    });
    try {
      if (bind) {
        final binding = await model.bindWallet(address, signature);
        if (!active()) return;
        setState(() {
          _binding = binding;
          _resetForm(false);
        });
      } else {
        final challenge = await model.walletChallenge(
          address,
          previous: _current,
        );
        if (active()) setState(() => _challenge = challenge);
      }
    } catch (error) {
      if (!active()) return;
      final code = error is ApiException ? backendErrorCode(error.body) : null;
      setState(() {
        _challenge = null;
        _error = switch (code) {
          100127 => const LocalFailure(
            'Срок запроса истёк. Запросите новый текст для подписи.',
            'The challenge expired. Request a new message to sign.',
          ).toString(),
          100129 => const LocalFailure(
            'Подпись не подошла. Проверьте адрес и подпишите новый текст.',
            'Invalid signature. Check the address and sign a new message.',
          ).toString(),
          _ => '$error',
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final account = widget.account;
    final enabled = widget.enabled && account.enabled && model.billingEnabled;
    final address = _address.text.trim();
    final signature = _signature.text.trim();
    final wallet = _current;
    final date = _binding?.boundAt ?? account.boundAt;
    final same =
        address.isNotEmpty && address.toLowerCase() == wallet?.toLowerCase();
    final editing = enabled && _action == _WalletAction.edit;
    final recipient = wallet == null ? null : account.instanceAddress;
    final deposit = _action == _WalletAction.deposit && recipient != null;
    final challenge = _challenge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        _CurrentAddress(wallet, date),
        if (enabled && !editing)
          WorkspaceSurface(
            key: const ValueKey('wallet-management'),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (_binding != null)
                  BillingFeedback(
                    success: t('Адрес подтверждён', 'Address verified'),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (recipient != null)
                      Semantics(
                        expanded: deposit,
                        child: CatalogButton(
                          label: t('Пополнить', 'Deposit'),
                          icon: deposit ? Icons.expand_less : Icons.add,
                          primary: true,
                          hint: 'wallet-deposit',
                          selected: deposit,
                          onPressed: () => setState(() {
                            _action = deposit ? null : _WalletAction.deposit;
                          }),
                        ),
                      ),
                    CatalogButton(
                      label: wallet == null
                          ? t('Привязать кошелёк', 'Link wallet')
                          : t('Сменить кошелёк', 'Change wallet'),
                      icon: wallet == null ? Icons.add_link : null,
                      hint: 'wallet-change',
                      primary: wallet == null,
                      onPressed: _busy
                          ? null
                          : () => setState(() => _resetForm(true)),
                    ),
                  ],
                ),
                if (deposit) ...[
                  WorkspaceStatusText(
                    label: t(
                      'Только ETH в Ethereum Mainnet с привязанного адреса. USDT не зачисляется.',
                      'Send only ETH on Ethereum Mainnet from your linked address. USDT is not credited.',
                    ),
                    tone: WorkspaceStatusTone.warning,
                  ),
                  IdentifierCard(
                    value: recipient,
                    kind: IdentifierKind.recipient,
                    label: t(
                      'Адрес инстанса для пополнения',
                      'Instance deposit address',
                    ),
                  ),
                  const WalletGuideLink(WalletGuide.deposit),
                ],
              ],
            ),
          ),
        if (editing)
          DetailSection(
            key: const ValueKey('wallet-management'),
            title: t('Подтверждение адреса', 'Verify address'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                WorkspaceStatusText(
                  label: t(
                    'Никому не передавайте приватный ключ.',
                    'Never share your private key.',
                  ),
                  tone: WorkspaceStatusTone.warning,
                ),
                Text(
                  wallet == null
                      ? t(
                          'Подтвердите адрес до первого перевода.',
                          'Verify the address before sending ETH.',
                        )
                      : t(
                          'Баланс и история сохранятся. После смены пополняйте только с нового адреса.',
                          'Your balance and history stay with you. After switching, send deposits only from the new address.',
                        ),
                ),
                BillingField(
                  wallet == null
                      ? t('Ваш адрес Ethereum', 'Your Ethereum address')
                      : t('Новый адрес Ethereum', 'New Ethereum address'),
                  _address,
                  enabled: !_busy,
                  hint: '0x…',
                  error: same
                      ? t(
                          'Этот адрес уже привязан',
                          'Already linked to this address',
                        )
                      : address.isNotEmpty && !validEthAddress(address)
                      ? t('Нужен адрес Ethereum', 'Enter an Ethereum address')
                      : null,
                  onChanged: (_) => setState(() {
                    _challenge = null;
                    _signature.clear();
                    _error = null;
                  }),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CatalogButton(
                      busy: _busy && challenge == null,
                      label: challenge == null
                          ? t(
                              'Запросить текст для подписи',
                              'Request message to sign',
                            )
                          : t('Обновить текст', 'Renew message'),
                      icon: challenge == null ? null : Icons.refresh,
                      primary: challenge == null,
                      onPressed: _busy || same || !validEthAddress(address)
                          ? null
                          : () => _submit(bind: false),
                    ),
                    CatalogButton(
                      label: t('Отмена', 'Cancel'),
                      icon: Icons.close,
                      onPressed: _busy
                          ? null
                          : () => setState(() => _resetForm(false)),
                    ),
                  ],
                ),
                if (challenge == null)
                  const WalletGuideLink(WalletGuide.create),
                if (_error != null) BillingFeedback(failure: _error),
              ],
            ),
          ),
        if (editing && challenge != null)
          DetailSection(
            title: t('Подпись сообщения', 'Sign the message'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text(
                  t(
                    'Подпишите текст без изменений в указанном кошельке через personal_sign до ${billingDate(challenge.expiresAt)}.',
                    'Sign this exact message in the specified wallet with personal_sign before ${billingDate(challenge.expiresAt)}.',
                  ),
                ),
                SelectableText(
                  challenge.message,
                  textScaler: codeTextScalerOf(context),
                  style: TextStyle(
                    fontFamily: codeFontOf(context),
                    fontSize: 13,
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: CatalogButton(
                    label: t('Скопировать текст', 'Copy message'),
                    icon: Icons.copy_outlined,
                    onPressed: () => Clipboard.setData(
                      ClipboardData(text: challenge.message),
                    ),
                  ),
                ),
                const WalletGuideLink(WalletGuide.sign),
                SecretVisibility(
                  builder: (hidden, toggle) => BillingField(
                    t('Подпись кошелька', 'Wallet signature'),
                    _signature,
                    enabled: !_busy,
                    hint: '0x…',
                    secret: hidden,
                    suffix: toggle,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                BillingConfirm(
                  label: wallet == null
                      ? t('Привязать кошелёк', 'Link wallet')
                      : t('Сменить кошелёк', 'Change wallet'),
                  description: wallet == null
                      ? t(
                          'Привязать адрес $address к этому аккаунту?',
                          'Link $address to this account?',
                        )
                      : t(
                          'Заменить $wallet на $address? Старый адрес перестанет действовать для этого аккаунта.',
                          'Replace $wallet with $address? The old address will stop working for this account.',
                        ),
                  busy: _busy,
                  onConfirm:
                      _busy ||
                          !RegExp(r'^0x[0-9a-fA-F]{130}$').hasMatch(signature)
                      ? null
                      : () => _submit(bind: true),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CurrentAddress extends StatelessWidget {
  const _CurrentAddress(this.address, this.boundAt);

  final String? address;
  final DateTime? boundAt;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    return WorkspaceSurface(
      key: const ValueKey('wallet-current-address'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (address case final value?) ...[
            IdentifierCard(
              value: value,
              kind: IdentifierKind.wallet,
              label: t('Текущий адрес Ethereum', 'Current Ethereum address'),
            ),
            if (boundAt case final date?)
              BillingLine(t('Привязан', 'Linked'), billingDate(date)),
          ] else
            Text(
              t('Кошелёк Ethereum не привязан.', 'No Ethereum wallet linked.'),
            ),
        ],
      ),
    );
  }
}
