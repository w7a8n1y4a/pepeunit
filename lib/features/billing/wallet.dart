import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../billing/amounts.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../locale/fonts.dart';
import '../workspace/workspace_page.dart';
import 'metrics.dart';
import '../secret_visibility.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import 'controls.dart';
import 'wallet_guide.dart';

class WalletPanel extends StatefulWidget {
  const WalletPanel({required this.account, required this.enabled, super.key});
  final BillingAccount account;
  final bool enabled;
  @override
  State<WalletPanel> createState() => _WalletPanelState();
}

class _WalletPanelState extends State<WalletPanel> {
  final _address = TextEditingController();
  final _signature = TextEditingController();
  WalletChallenge? _challenge;
  WalletBinding? _binding;
  String? get _current => _binding?.address ?? widget.account.address;
  bool _editing = false;
  bool _deposit = false;

  void _edit(bool value) {
    setState(() {
      _editing = value;
      _deposit = false;
      _address.clear();
      _signature.clear();
      _challenge = null;
      _error = null;
    });
  }

  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _address.dispose();
    _signature.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool bind}) async {
    if (_busy) return;
    final model = AppScope.of(context);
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
        if (!mounted) return;
        _binding = binding;
        _edit(false);
      } else {
        final challenge = await model.walletChallenge(
          address,
          previous: _current,
        );
        if (mounted) setState(() => _challenge = challenge);
      }
    } catch (error) {
      if (!mounted) return;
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
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final account = widget.account;
    final address = _address.text.trim();
    final signature = _signature.text.trim();
    final wallet = _current;
    final date = _binding?.boundAt ?? account.boundAt;
    final same =
        address.isNotEmpty && address.toLowerCase() == wallet?.toLowerCase();
    final editing = widget.enabled && _editing;
    return DetailSection(
      title: t('Кошелёк Ethereum', 'Ethereum wallet'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (wallet != null)
            WalletAddress(
              address: wallet,
              label: t('Ваш адрес', 'Your address'),
            )
          else
            Text(
              t(
                'Кошелёк для пополнения ещё не привязан.',
                'No deposit wallet linked yet.',
              ),
            ),
          if (date != null && !editing)
            Text(
              t('Привязан ${billingDate(date)}', 'Linked ${billingDate(date)}'),
              style: const TextStyle(color: workspaceSecondary),
            ),
          if (_binding != null && !editing)
            BillingFeedback(
              success: t('Адрес подтверждён', 'Address verified'),
            ),
          if (widget.enabled)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (wallet != null &&
                    account.instanceAddress != null &&
                    !editing)
                  CatalogButton(
                    label: t('Пополнить', 'Deposit'),
                    icon: Icons.add,
                    primary: true,
                    hint: 'wallet-deposit',
                    selected: _deposit,
                    onPressed: () => setState(() => _deposit = !_deposit),
                  ),
                CatalogButton(
                  label: editing
                      ? t('Отмена', 'Cancel')
                      : wallet == null
                      ? t('Привязать кошелёк', 'Link wallet')
                      : t('Сменить кошелёк', 'Change wallet'),
                  icon: editing
                      ? Icons.close
                      : Icons.account_balance_wallet_outlined,
                  hint: 'wallet-change',
                  primary: wallet == null && !editing,
                  onPressed: _busy ? null : () => _edit(!editing),
                ),
              ],
            ),
          if (widget.enabled && !editing)
            const WalletGuideLink(WalletGuide.create),
          if (widget.enabled &&
              _deposit &&
              wallet != null &&
              account.instanceAddress != null) ...[
            const Divider(height: 1, color: workspaceBorder),
            Text(
              t(
                'Отправляйте только ETH в сети Ethereum Mainnet с привязанного кошелька на адрес инстанса. Переводы в USDT не зачисляются.',
                'Send only ETH on Ethereum Mainnet from the linked wallet to the instance address. USDT transfers are not credited.',
              ),
            ),
            WalletAddress(
              address: account.instanceAddress!,
              label: t(
                'Адрес инстанса для пополнения',
                'Instance deposit address',
              ),
              recipient: true,
            ),
          ],
          if (editing) ...[
            const Divider(height: 1, color: workspaceBorder),
            Text(
              wallet == null
                  ? t(
                      'Подтвердите адрес до первого перевода. Никому не передавайте приватный ключ.',
                      'Verify the address before your first transfer. Never share your private key.',
                    )
                  : t(
                      'Подпишите сообщение новым кошельком. Баланс и история сохранятся. После смены пополняйте только с нового адреса.',
                      'Sign the message with the new wallet. Your balance and history will stay with your account. Use only the new address for future deposits.',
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
            if (_challenge == null) const WalletGuideLink(WalletGuide.create),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CatalogButton(
                busy: _busy && _challenge == null,
                label: t(
                  'Запросить текст для подписи',
                  'Request message to sign',
                ),
                onPressed: _busy || same || !validEthAddress(address)
                    ? null
                    : () => _submit(bind: false),
              ),
            ),
            if (_challenge case final challenge?) ...[
              Text(
                t(
                  'Подпишите текст без изменений в своём кошельке через personal_sign до ${billingDate(challenge.expiresAt)}.',
                  'Sign the exact message using personal_sign in your wallet before ${billingDate(challenge.expiresAt)}.',
                ),
              ),
              SelectableText(challenge.message),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CatalogButton(
                  label: t('Скопировать текст', 'Copy message'),
                  icon: Icons.copy_outlined,
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: challenge.message)),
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
            if (_error != null) BillingFeedback(failure: _error),
          ],
        ],
      ),
    );
  }
}

class WalletAddress extends StatelessWidget {
  const WalletAddress({
    required this.address,
    required this.label,
    this.recipient = false,
    super.key,
  });

  final String address;
  final String label;
  final bool recipient;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final color = recipient ? availableColor : mainBalanceColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: color.withValues(alpha: .08),
        border: Border.all(color: color.withValues(alpha: .32)),
      ),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Row(
                  spacing: 6,
                  children: [
                    Icon(
                      recipient
                          ? Icons.south_west
                          : Icons.account_balance_wallet_outlined,
                      color: color,
                      size: 18,
                    ),
                    Expanded(
                      child: Text(label, style: TextStyle(color: color)),
                    ),
                  ],
                ),
                SelectableText(
                  address,
                  textScaler: codeTextScalerOf(context),
                  style: TextStyle(
                    fontFamily: codeFontOf(context),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          CatalogButton(
            label: recipient
                ? t('Скопировать адрес инстанса', 'Copy instance address')
                : t('Скопировать адрес кошелька', 'Copy wallet address'),
            icon: Icons.copy_outlined,
            iconOnly: true,
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              String result;
              try {
                await Clipboard.setData(ClipboardData(text: address));
                result = t('Адрес скопирован', 'Address copied');
              } on PlatformException {
                result = t(
                  'Не удалось скопировать адрес',
                  'Could not copy address',
                );
              }
              if (context.mounted) {
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(result)));
              }
            },
          ),
        ],
      ),
    );
  }
}
