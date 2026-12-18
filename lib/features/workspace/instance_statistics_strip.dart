import 'package:flutter/material.dart';

import '../../dashboards/dashboard_values.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import 'statistics_strip.dart';

class InstanceStatisticsStrip extends StatelessWidget {
  const InstanceStatisticsStrip({
    required this.id,
    required this.language,
    required this.repositories,
    required this.devices,
    required this.connectionsPercent,
    required this.users,
    this.activeInstances,
    this.favoriteRepositories = false,
    super.key,
  });

  final String id;
  final String language;
  final int? activeInstances;
  final int? repositories;
  final int? devices;
  final double? connectionsPercent;
  final int? users;
  final bool favoriteRepositories;

  @override
  Widget build(BuildContext context) {
    final connections = connectionsPercent;
    String t(String ru, String en) => localized(language, ru, en);
    String count(int? value) =>
        value == null ? '—' : pieceCount(language, value);
    return WorkspaceStatisticsStrip(
      id: id,
      tiles: [
        if (activeInstances case final instances?)
          StatisticsTile(
            id: 'active-instances',
            label: t('Активные инстансы', 'Active instances'),
            value: count(instances),
            color: const Color(0xFF9ED493),
          ),
        StatisticsTile(
          id: 'repositories',
          label: t('Публичные репозитории', 'Public repositories'),
          value: count(repositories),
          color: const Color(0xFFC5B3FF),
          hint: favoriteRepositories
              ? t('На избранном инстансе', 'On the favorite instance')
              : null,
        ),
        StatisticsTile(
          id: 'devices',
          label: t('Публичные аппараты', 'Public units'),
          value: count(devices),
          color: const Color(0xFF89C9FF),
        ),
        StatisticsTile(
          id: 'connections',
          label: t('Связи', 'Connections'),
          value: connections == null
              ? '—'
              : dashboardNumberLabel(
                  connections,
                  language: language,
                  unit: '%',
                ),
          color: const Color(0xFF68DBC8),
        ),
        StatisticsTile(
          id: 'users',
          label: t('Пользователи', 'Users'),
          value: count(users),
          color: const Color(0xFFF4A5C3),
        ),
      ],
    );
  }
}
