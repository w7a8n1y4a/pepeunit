import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/alerts.dart';
import '../../account/identity.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../workspace/workspace_page.dart';
import 'account_action_card.dart';
import 'error_reader.dart';

class AccountRegisterPage extends StatefulWidget {
  const AccountRegisterPage({super.key});

  @override
  State<AccountRegisterPage> createState() => _AccountRegisterPageState();
}

class _AccountRegisterPageState extends State<AccountRegisterPage> {
  String? _failure;
  var _busy = false;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (AppScope.of(context).vault.hasKey) context.go('/people');
      _watchRegistration();
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final cooling = model.registrationCooldownLeft;
    final locked = cooling > Duration.zero;
    return WorkspacePage(
      title: localized(language, 'Регистрация', 'Registration'),
      onBack: () => popOrHome(context),
      maxWidth: 620,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          AccountActionCard(
            title: localized(language, 'Генерация ключа', 'Generate key'),
            description: localized(
              language,
              'Создайте ключ на этом устройстве. После регистрации скачайте его в профиле.',
              'Create a key on this device. Download it from your profile after registration.',
            ),
            icon: 'assets/icons/actions/key_gen.svg',
            hint: 'generate',
            accent: addColor,
            onPressed: locked || _busy ? null : () => _generate(language),
            cooldown: locked && !_busy ? cooldownClock(cooling) : null,
            busy: _busy,
          ),
          if (_failure case final failure?)
            WorkspaceSurface(
              padding: const EdgeInsets.all(12),
              color: errorColor.withValues(alpha: .44),
              child: ErrorCell(
                message: failure,
                copyLabel: localized(language, 'Скопировать', 'Copy'),
              ),
            ),
        ],
      ),
    );
  }

  void _watchRegistration() {
    _clock?.cancel();
    if (!mounted ||
        AppScope.of(context).registrationCooldownLeft == Duration.zero) {
      _clock = null;
      return;
    }
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (AppScope.of(context).registrationCooldownLeft == Duration.zero) {
        _clock?.cancel();
        _clock = null;
      }
    });
  }

  Future<void> _generate(String language) async {
    if (_busy) return;
    final model = AppScope.of(context);
    if (model.registrationCooldownLeft != Duration.zero) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await model.holdRegistration();
      if (!mounted) return;
      _watchRegistration();
      final (publicKey, secretKey) = await compute(generateMlDsa87KeyPair, 0);
      if (!mounted) return;
      await model.adoptIdentity(
        Identity(publicKey: publicKey, secretKey: secretKey),
      );
      if (!mounted) return;
      context.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = localized(
          language,
          'Не удалось создать ключ',
          'The key could not be created',
        );
      });
    }
  }
}
