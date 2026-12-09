import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/alerts.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../workspace/workspace_page.dart';
import 'account_action_card.dart';
import 'account_profile_page.dart';

class AccountMenuPage extends StatelessWidget {
  const AccountMenuPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    return vault.hasKey
        ? AccountProfilePage(key: ValueKey(vault.publicKey))
        : const _AccountEntry();
  }
}

class _AccountEntry extends StatefulWidget {
  const _AccountEntry();

  @override
  State<_AccountEntry> createState() => _AccountEntryState();
}

class _AccountEntryState extends State<_AccountEntry> {
  Timer? _clock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watchRegistration();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _watchRegistration() {
    _clock?.cancel();
    final model = AppScope.of(context);
    if (model.registrationCooldownLeft == Duration.zero ||
        ModalRoute.of(context)?.isCurrent == false) {
      _clock = null;
      return;
    }
    _clock = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) {
        timer.cancel();
        return;
      }
      setState(() {});
      if (model.registrationCooldownLeft == Duration.zero) timer.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final cooling = model.registrationCooldownLeft;
    final locked = cooling > Duration.zero;
    final signIn = localized(language, 'Вход', 'Login');
    final register = localized(language, 'Регистрация', 'Registration');
    void openRegistration() {
      if (model.registrationCooldownLeft == Duration.zero) {
        context.push('/people/register');
      }
    }

    final loginCard = AccountActionCard(
      title: signIn,
      description: localized(
        language,
        'Войдите с сохранённым файлом приватного ключа.',
        'Sign in with your saved private key file.',
      ),
      icon: 'assets/icons/actions/signin.svg',
      hint: 'login',
      accent: accessColor,
      onPressed: () => context.push('/people/login'),
    );
    final registrationCard = AccountActionCard(
      title: register,
      description: localized(
        language,
        'Создайте аккаунт и сохраните новый ключ.',
        'Create an account and save your new key.',
      ),
      icon: 'assets/icons/actions/key_gen.svg',
      hint: 'registration',
      accent: addColor,
      onPressed: locked ? null : openRegistration,
      cooldown: locked ? cooldownClock(cooling) : null,
    );
    return WorkspacePage(
      title: localized(language, 'Аккаунт', 'Account'),
      onBack: () => popOrHome(context),
      maxWidth: 920,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [loginCard, registrationCard],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Expanded(child: loginCard),
                Expanded(child: registrationCard),
              ],
            ),
          );
        },
      ),
    );
  }
}
