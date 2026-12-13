import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../dashboards/dashboard_values.dart';
import '../../instances/dashboard.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../workspace/workspace_page.dart';

class NetworkStatistics extends StatefulWidget {
  const NetworkStatistics({
    required this.language,
    required this.statistics,
    super.key,
  });

  final String language;
  final FederationStatistics statistics;

  @override
  State<NetworkStatistics> createState() => _NetworkStatisticsState();
}

class _NetworkStatisticsState extends State<NetworkStatistics> {
  static const _spacing = 8.0;
  static const _labelSize = 14.0;
  static const _valueSize = 30.0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    final statistics = widget.statistics;
    final connections = statistics.connectionsPercent;
    String t(String ru, String en) => localized(language, ru, en);
    final tiles = [
      (
        'active-instances',
        t('Активные инстансы', 'Active instances'),
        pieceCount(language, statistics.activeInstances),
        const Color(0xFF9ED493),
        null,
      ),
      (
        'repositories',
        t('Репозитории', 'Repositories'),
        pieceCount(language, statistics.repositories),
        const Color(0xFFC5B3FF),
        t('На избранном инстансе', 'On the favorite instance'),
      ),
      (
        'devices',
        t('Аппараты', 'Units'),
        pieceCount(language, statistics.devices),
        const Color(0xFF89C9FF),
        null,
      ),
      (
        'connections',
        t('Соединения', 'Connections'),
        connections == null
            ? '—'
            : dashboardNumberLabel(connections, language: language, unit: '%'),
        const Color(0xFF68DBC8),
        null,
      ),
      (
        'users',
        t('Пользователи', 'Users'),
        pieceCount(language, statistics.users),
        const Color(0xFFF4A5C3),
        null,
      ),
    ];
    final scaler = MediaQuery.textScalerOf(context);
    final labelSize = scaler.scale(_labelSize);
    final tileWidth = 120 * math.max(1.0, labelSize / _labelSize);
    final minWidth = tiles.length * tileWidth + (tiles.length - 1) * _spacing;
    final height = 26 + 2 * labelSize * 1.2 + scaler.scale(_valueSize) * 1.1;

    return LayoutBuilder(
      key: const ValueKey('home-network-statistics'),
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : minWidth;
        final row = SizedBox(
          width: math.max(minWidth, width),
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _spacing,
            children: [
              for (final (id, title, value, accent, hint) in tiles)
                Expanded(
                  child: WorkspaceSurface(
                    key: ValueKey('home-network-stat-$id'),
                    color: accent.withValues(alpha: .48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _label(title, hint),
                        FittedBox(
                          alignment: AlignmentDirectional.centerStart,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            value,
                            maxLines: 1,
                            style: TextStyle(
                              color: accent,
                              fontSize: _valueSize,
                              height: 1.1,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
        if (width >= minWidth) return row;
        return Scrollbar(
          key: const ValueKey('home-network-statistics-scrollbar'),
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 8),
            child: row,
          ),
        );
      },
    );
  }

  Widget _label(String title, String? hint) {
    final label = Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: workspaceSecondary,
        fontSize: _labelSize,
        height: 1.2,
      ),
    );
    return hint == null ? label : Tooltip(message: hint, child: label);
  }
}
