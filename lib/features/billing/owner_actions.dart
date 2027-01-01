import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';

class OwnerAction extends StatefulWidget {
  const OwnerAction({required this.userUuid, super.key});

  final String userUuid;

  @override
  State<OwnerAction> createState() => _OwnerActionState();
}

class _OwnerActionState extends State<OwnerAction> {
  BigInt? _amount;
  BigInt? _pending;
  bool get _busy => _pending != null;
  String? _error;
  int _completed = 0;
  BigInt? _confirm;
  BigInt? _sent;

  Future<void> _submit(BigInt amount) async {
    if (_busy) return;
    final model = AppScope.of(context);
    setState(() {
      _pending = amount;
      _confirm = null;
      _error = null;
      _sent = null;
    });
    try {
      await model.grantBonus(widget.userUuid, amount);
      if (!mounted) return;
      setState(() {
        _completed++;
        _sent = amount;
        _amount = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final user = widget.userUuid;
    final own = user == model.target?.userUuid;
    final account = own ? model.currentBillingAccount : null;
    final wei = _amount ?? BigInt.zero;
    final amount = model.vault.billingUnit.amount(wei);
    final ready = wei > BigInt.zero && !_busy;
    final pending = _confirm;
    return DetailSection(
      title: own
          ? t('Мои бонусы', 'My bonus')
          : t('Бонусы пользователя', 'User bonus'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (account != null)
            BillingLine.amount(
              t('Бонусный баланс', 'Bonus balance'),
              account.bonus,
            ),
          AmountField(
            t('Сумма', 'Amount'),
            key: ValueKey(_completed),
            enabled: !_busy,
            onChanged: (amount) => setState(() {
              _amount = amount;
              _confirm = null;
              _sent = null;
              _error = null;
            }),
          ),
          if (pending == null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                CatalogButton(
                  label: t('Начислить бонусы', 'Grant bonus'),
                  hint: 'bonus-grant',
                  primary: true,
                  busy: _pending?.isNegative == false,
                  onPressed: ready
                      ? () => setState(() => _confirm = wei)
                      : null,
                ),
                CatalogButton(
                  label: t('Списать бонусы', 'Deduct bonus'),
                  hint: 'bonus-deduct',
                  busy: _pending?.isNegative == true,
                  danger: true,
                  onPressed: ready
                      ? () => setState(() => _confirm = -wei)
                      : null,
                ),
              ],
            )
          else ...[
            Text(
              pending.isNegative
                  ? t(
                      'Списать $amount с бонусного баланса пользователя $user?',
                      'Deduct $amount from the bonus balance of $user?',
                    )
                  : t(
                      'Начислить $amount пользователю $user?',
                      'Grant $amount to $user?',
                    ),
            ),
            if (pending.isNegative)
              Text(
                t(
                  'Бонусный баланс может стать отрицательным. Основной баланс и суточный лимит не изменятся.',
                  'The bonus balance can go below zero. The main balance and daily limit stay unchanged.',
                ),
                style: TextStyle(color: WorkspaceStatusTone.warning.color),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                CatalogButton(
                  label: t('Отмена', 'Cancel'),
                  onPressed: () => setState(() => _confirm = null),
                ),
                CatalogButton(
                  label: t('Подтвердить', 'Confirm'),
                  danger: pending.isNegative,
                  primary: true,
                  onPressed: () => _submit(pending),
                ),
              ],
            ),
          ],
          if (_sent != null || _error != null)
            BillingFeedback(
              failure: _error,
              success: _sent?.isNegative == true
                  ? t('Бонусы списаны', 'Bonus deducted')
                  : t('Бонусы начислены', 'Bonus granted'),
            ),
        ],
      ),
    );
  }
}

class OwnerAnnouncements extends StatefulWidget {
  const OwnerAnnouncements({super.key});

  @override
  State<OwnerAnnouncements> createState() => _OwnerAnnouncementsState();
}

class _OwnerAnnouncementsState extends State<OwnerAnnouncements> {
  static const _maxLength = 4096;
  final _message = TextEditingController();
  String? _failure;
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _edited(String _) => setState(() {
    _failure = null;
    _sent = false;
  });

  Future<void> _send(String message) async {
    if (_busy) return;
    final model = AppScope.of(context);
    setState(() {
      _failure = null;
      _busy = true;
      _sent = false;
    });
    try {
      await model.broadcastNotice(message);
      if (!mounted) return;
      setState(() {
        _message.clear();
        _sent = true;
      });
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final text = _message.text.trim();
    final count = text.runes.length;
    final error = count > _maxLength
        ? t(
            'Сократите сообщение до 4 096 символов.',
            'Shorten the message to 4,096 characters or fewer.',
          )
        : text.contains('\x00')
        ? t('Удалите нулевой символ.', 'Remove the null character.')
        : null;
    final ready = text.isNotEmpty && error == null && !_busy;
    return DetailSection(
      title: t('Оповещение всех пользователей', 'Notify all users'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          BillingField(
            t('Сообщение', 'Message'),
            _message,
            help: '$count / $_maxLength',
            maxLines: 5,
            enabled: !_busy,
            onChanged: _edited,
            error: error,
          ),
          Text(t('Предпросмотр', 'Preview'), style: workspaceTableTitle),
          SelectableText(
            text.isEmpty ? t('Введите сообщение.', 'Enter a message.') : text,
          ),
          BillingConfirm(
            key: ValueKey(text),
            label: t('Отправить всем', 'Send to everyone'),
            description: t(
              'Отправить это оповещение всем пользователям инстанса?',
              'Send this announcement to every user on the instance?',
            ),
            onConfirm: ready ? () => _send(text) : null,
            busy: _busy,
          ),
          if (_sent || _failure != null)
            BillingFeedback(
              failure: _failure,
              success: t('Оповещение отправлено', 'Announcement sent'),
            ),
        ],
      ),
    );
  }
}
