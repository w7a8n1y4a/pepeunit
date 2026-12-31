import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../billing/account.dart';
import '../../billing/amounts.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../secret_visibility.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import 'controls.dart';

class WalletPanel extends StatefulWidget {
  const WalletPanel({required this.account, required this.onBound, super.key});
  final BillingAccount account;
  final VoidCallback onBound;
  @override
  State<WalletPanel> createState() => _WalletPanelState();
}

class _WalletPanelState extends State<WalletPanel> {
  final _address = TextEditingController();
  final _signature = TextEditingController();
  WalletChallenge? _challenge;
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
        await model.bindWallet(address, signature);
        if (mounted) widget.onBound();
      } else {
        final challenge = await model.walletChallenge(address);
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
    return DetailSection(
      title: t('Кошелёк Ethereum', 'Ethereum wallet'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (account.address case final wallet?) ...[
            BillingLine(t('Ваш адрес', 'Your address'), wallet),
            if (account.boundAt case final date?)
              BillingLine(t('Привязан', 'Linked'), billingDate(date)),
            if (account.enabled && account.instanceAddress != null) ...[
              Text(
                t(
                  'Для пополнения отправьте ETH только с привязанного кошелька в сети Ethereum Mainnet.',
                  'Deposit ETH from the linked wallet on Ethereum Mainnet only.',
                ),
              ),
              BillingLine(
                t('Адрес инстанса', 'Instance address'),
                account.instanceAddress!,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CatalogButton(
                  label: t(
                    'Скопировать адрес инстанса',
                    'Copy instance address',
                  ),
                  icon: Icons.copy_outlined,
                  onPressed: () => Clipboard.setData(
                    ClipboardData(text: account.instanceAddress!),
                  ),
                ),
              ),
            ],
          ] else ...[
            Text(
              t(
                'Привяжите кошелёк до первого перевода. Адрес закрепляется за аккаунтом навсегда. Никому не передавайте приватный ключ.',
                'Link your wallet before the first transfer. The link is permanent. Never share your private key.',
              ),
            ),
            BillingField(
              t('Ваш адрес Ethereum', 'Your Ethereum address'),
              _address,
              enabled: !_busy,
              hint: '0x…',
              error: address.isNotEmpty && !validEthAddress(address)
                  ? t('Нужен адрес Ethereum', 'Enter an Ethereum address')
                  : null,
              onChanged: (_) => setState(() {
                _challenge = null;
                _signature.clear();
                _error = null;
              }),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CatalogButton(
                busy: _busy && _challenge == null,
                label: t(
                  'Запросить текст для подписи',
                  'Request message to sign',
                ),
                onPressed: _busy || !validEthAddress(address)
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
                label: t('Привязать кошелёк', 'Link wallet'),
                description: t(
                  'Закрепить адрес $address за этим аккаунтом навсегда?',
                  'Permanently link $address to this account?',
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
