import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/alerts.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../workspace/workspace_page.dart';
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

    final shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.circular(5),
    );
    return WorkspacePage(
      title: localized(language, 'Аккаунт', 'Account'),
      onBack: () => popOrHome(context),
      maxWidth: 700,
      child: WorkspaceSurface(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            Text(
              localized(
                language,
                'Войдите с файлом ключа или создайте аккаунт.',
                'Sign in with a key file or create an account.',
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                HintTarget(
                  id: 'login',
                  title: signIn,
                  color: workspaceSecondary,
                  child: FilledButton.icon(
                    onPressed: () => context.push('/people/login'),
                    style: FilledButton.styleFrom(shape: shape),
                    icon: const Icon(Icons.login),
                    label: Text(signIn),
                  ),
                ),
                HintTarget(
                  id: 'registration',
                  title: register,
                  color: addColor,
                  child: Semantics(
                    button: true,
                    enabled: !locked,
                    label: register,
                    value: locked ? cooldownClock(cooling) : null,
                    onTap: locked ? null : openRegistration,
                    excludeSemantics: true,
                    child: OutlinedButton(
                      onPressed: locked ? null : openRegistration,
                      style: OutlinedButton.styleFrom(
                        shape: shape,
                        foregroundColor: addColor,
                        side: BorderSide(
                          color: locked ? workspaceBorder : addColor,
                        ),
                      ),
                      child: Text(register),
                    ),
                  ),
                ),
                if (locked)
                  ExcludeSemantics(
                    child: Text(
                      cooldownClock(cooling),
                      style: const TextStyle(color: workspaceSecondary),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
