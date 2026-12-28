import 'package:flutter/material.dart';

import '../../app_scope.dart';
import 'account_menu_page.dart';
import 'account_profile_page.dart';

/// The old settings address opens the profile application preferences.
class AccountSettingsPage extends StatelessWidget {
  const AccountSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    return vault.hasKey
        ? AccountProfilePage(
            key: ValueKey(vault.publicKey),
            settingsAnchor: ProfileSettingsAnchor.application,
          )
        : const AccountMenuPage();
  }
}
