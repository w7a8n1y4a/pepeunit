import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../billing/amounts.dart';
import '../../billing/calculator.dart';
import '../../billing/settings.dart';
import '../../dashboards/dashboard_values.dart';
import '../../instances/settings_catalog.dart';
import '../../locale/languages.dart';
import '../workspace/detail_layout.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';
import 'controls.dart';
import 'metrics.dart';

class OwnerResources extends StatelessWidget {
  const OwnerResources({
    required this.draft,
    required this.samples,
    required this.field,
    required this.feedback,
    super.key,
  });

  final BillingDraft draft;
  final List<BillingSample> samples;
  final Widget Function(SettingField) field;
  final List<Widget> feedback;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final databases = hardwareFields.where(
      (f) => f.key.endsWith('_size_limit'),
    );
    final network = hardwareFields.where(
      (f) => f.key.startsWith('pu_instance_network_'),
    );
    // An incomplete limit only blanks the measurements that depend on it.
    final plan = BillingPlan.fromSettings({
      ...draft.settings,
      for (final edit in draft.patch.entries)
        if (edit.value != null) edit.key: edit.value,
    });
    final hasDisk = databases.every((f) => draft.read(f.key) != null);
    final load =
        samples.isNotEmpty &&
            plan.capacity > BigInt.zero &&
            plan.speed > BigInt.zero &&
            plan.traffic > BigInt.zero
        ? BillingLoad.fromSamples(samples, plan)
        : null;
    final capacity = SizeUnit.mib.format(plan.capacity);
    StatisticsTile usage(
      String id,
      String label,
      double? percent,
      Color color,
    ) => StatisticsTile(
      id: id,
      label: label,
      value: percent == null
          ? '—'
          : dashboardNumberLabel(percent, language: language, unit: '%'),
      color: percent != null && percent >= 90
          ? WorkspaceStatusTone.error.color
          : percent != null && percent >= 70
          ? spendingColor
          : color,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        WorkspaceStatisticsStrip(
          id: 'billing-resources',
          minimumTileWidth: 100,
          fillLastRow: true,
          tiles: [
            StatisticsTile(
              id: 'capacity',
              label: t('Лимит двух БД', 'Database limit'),
              value: hasDisk ? t('$capacity МиБ', '$capacity MiB') : '—',
              color: mainBalanceColor,
            ),
            usage(
              'disk',
              t('Занято на диске', 'Disk usage'),
              hasDisk ? load?.percentages[Resource.disk] : null,
              bonusColor,
            ),
            usage(
              'channel',
              t('Загрузка канала', 'Channel usage'),
              draft.read('pu_instance_network_speed_limit') == null
                  ? null
                  : load?.channel,
              const Color(0xFF89C9FF),
            ),
            usage(
              'traffic',
              t('Прогноз за месяц', 'Monthly forecast'),
              draft.read('pu_instance_network_monthly_traffic_limit') == null
                  ? null
                  : load?.forecast,
              availableColor,
            ),
          ],
        ),
        ...feedback,
        WorkspaceSurface(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Semantics(
                header: true,
                child: Text(
                  t('Базы данных', 'Databases'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              BillingGrid(
                children: [for (final item in databases) field(item)],
              ),
            ],
          ),
        ),
        DetailSection(
          title: t('Сеть', 'Network'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              BillingGrid(children: [for (final item in network) field(item)]),
              if (draft.patch.containsKey(instanceNetworkInterfacesSetting) ||
                  draft.patch.containsKey(
                    'pu_instance_network_traffic_reset_day',
                  ))
                Text(
                  t(
                    'Прогноз изменится после новых замеров трафика.',
                    'The forecast updates with new traffic samples.',
                  ),
                  style: const TextStyle(color: workspaceSecondary),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
