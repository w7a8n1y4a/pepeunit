import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';
import 'public_instance_dashboard.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final url = model.target?.url;
    return WorkspacePage(
      title: localized(language, 'Главная', 'Home'),
      child: url == null
          ? const SizedBox.shrink()
          : PublicInstanceDashboardContent(key: ValueKey(url), url: url),
    );
  }
}
