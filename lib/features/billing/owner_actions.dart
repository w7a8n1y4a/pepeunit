import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../locale/languages.dart';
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
  bool _busy = false;
  String? _error;
  int _completed = 0;
  bool _sent = false;

  Future<void> _submit(String user, BigInt amount) async {
    if (_busy) return;
    final model = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
      _sent = false;
    });
    try {
      await model.grantBonus(user, amount);
      if (!mounted) return;
      setState(() {
        _completed++;
        _sent = true;
        _amount = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final user = widget.userUuid;
    final wei = _amount ?? BigInt.zero;
    final amount = CurrencyUnit.eth.amount(wei);
    return DetailSection(
      title: t('Бонусы пользователя', 'User bonus'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          AmountField(
            t('Разовое начисление', 'One-time credit'),
            key: ValueKey(_completed),
            enabled: !_busy,
            onChanged: (amount) => setState(() {
              _amount = amount;
              _sent = false;
              _error = null;
            }),
          ),
          BillingConfirm(
            label: t('Начислить бонусы', 'Grant bonus'),
            description: t(
              'Начислить $amount пользователю $user?',
              'Grant $amount to $user?',
            ),
            busy: _busy,
            onConfirm: wei <= BigInt.zero || _busy
                ? null
                : () => _submit(user, wei),
          ),
          if (_sent || _error != null)
            BillingFeedback(
              failure: _error,
              success: t('Бонусы начислены', 'Bonus granted'),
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
            maxLines: 5,
            enabled: !_busy,
            onChanged: _edited,
            error: error,
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(t('Предпросмотр', 'Preview')),
              Text(
                '$count / $_maxLength',
                style: TextStyle(
                  color: error == null
                      ? workspaceSecondary
                      : WorkspaceStatusTone.error.color,
                ),
              ),
            ],
          ),
          WorkspaceSurface(
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              text.isEmpty ? t('Введите сообщение.', 'Enter a message.') : text,
            ),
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
