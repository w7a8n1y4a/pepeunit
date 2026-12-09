import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import 'instance_page.dart';

/// A settings deep link opens its category in the instance workspace.
class SettingCategoryPage extends StatelessWidget {
  const SettingCategoryPage({required this.categoryId, super.key});

  final String categoryId;

  @override
  Widget build(BuildContext context) => InstancePage(
    url: AppScope.of(context).target?.url ?? '',
    initialSection: categoryId,
  );
}
