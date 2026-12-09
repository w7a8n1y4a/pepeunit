import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import 'instance_page.dart';

/// Preserves links to the old management address as an entry to settings.
class InstanceTunePage extends StatelessWidget {
  const InstanceTunePage({super.key});

  @override
  Widget build(BuildContext context) => InstancePage(
    url: AppScope.of(context).target?.url ?? '',
    initialSection: 'settings',
  );
}
