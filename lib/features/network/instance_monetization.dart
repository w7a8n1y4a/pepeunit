import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../billing/history.dart';
import '../billing/tabs.dart';
import '../workspace/detail_tabs.dart';
import 'calibration_command.dart';
import 'instance_sections.dart';
import 'instance_settings_content.dart';

class InstanceMonetization extends StatelessWidget {
  const InstanceMonetization({
    required this.tabs,
    required this.section,
    required this.onSelect,
    this.refreshRevision = 0,
    super.key,
  });

  final List<MonetizationTab> tabs;
  final String section;
  final int refreshRevision;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final active =
        tabs.where((tab) => tab.id == section).firstOrNull ?? tabs.first;
    final editing =
        active == MonetizationTab.billing ||
        active == MonetizationTab.wallet ||
        active == MonetizationTab.resources;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (tabs.length > 1) ...[
          BillingTabs<MonetizationTab>(
            label: InstanceSection.billing.label(language),
            value: active,
            tabs: [
              for (final tab in tabs)
                DetailTab(
                  value: tab,
                  label: tab.label(language),
                  icon: switch (tab) {
                    MonetizationTab.billing => Icons.calculate_outlined,
                    MonetizationTab.wallet =>
                      Icons.account_balance_wallet_outlined,
                    MonetizationTab.resources => Icons.dns_outlined,
                    MonetizationTab.calibration => Icons.speed_outlined,
                    MonetizationTab.history => Icons.history,
                  },
                  hint: tab.id,
                ),
            ],
            onChanged: (tab) => onSelect(tab.id),
          ),
          const SizedBox(height: 12),
        ],
        if (tabs.contains(MonetizationTab.billing))
          Visibility(
            visible: editing,
            maintainState: true,
            child: InstanceSettingsContent(
              categoryId: 'resource-limits',
              active: editing,
              tab: active,
              refreshRevision: refreshRevision,
            ),
          ),
        if (active == MonetizationTab.calibration)
          CalibrationCommand(refreshRevision: refreshRevision),
        if (active == MonetizationTab.history)
          BillingHistory(instance: true, refreshRevision: refreshRevision),
      ],
    );
  }
}
