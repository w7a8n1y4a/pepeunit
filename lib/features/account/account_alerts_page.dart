import 'package:flutter/material.dart';

import '../../app_scope.dart';
import 'account_menu_page.dart';
import 'account_profile_page.dart';

/// Direct links open the notification settings inside the profile.
class AccountAlertsPage extends StatelessWidget {
  const AccountAlertsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = AppScope.of(context).vault;
    return vault.hasKey
        ? AccountProfilePage(
            key: ValueKey(vault.publicKey),
            settingsAnchor: ProfileSettingsAnchor.notifications,
          )
        : const AccountMenuPage();
  }
}
