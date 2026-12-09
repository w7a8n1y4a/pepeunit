import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../locale/languages.dart';
import '../../units/unit.dart';
import '../../units/unit_read.dart';
import '../workspace/workspace_page.dart';

/// Firmware tags and the latest telemetry on the unit overview.
class UnitFacts extends StatelessWidget {
  const UnitFacts({required this.unit, required this.language, super.key});

  final Unit unit;
  final String language;

  @override
  Widget build(BuildContext context) {
    final telemetry = [
      (
        localized(language, 'Сеть', 'Network'),
        Icons.lan_outlined,
        networkLines(unit, language),
      ),
      (
        localized(language, 'ОЗУ', 'RAM'),
        Icons.memory_outlined,
        ramLines(unit, language),
      ),
      (
        localized(language, 'Флеш-память', 'Flash'),
        Icons.storage_outlined,
        flashLines(unit, language),
      ),
      (
        localized(language, 'Время', 'Time'),
        Icons.schedule_outlined,
        deviceTimeLines(unit.state, language),
      ),
      (
        localized(language, 'Процессор', 'CPU'),
        Icons.speed_outlined,
        cpuLines(unit.state, language),
      ),
    ];
    final tiles = [
      (
        localized(language, 'Обновления', 'Updates'),
        Icons.system_update_alt,
        updateLines(unit, language),
      ),
      for (final tile in telemetry)
        if (tile.$3.singleOrNull != '—') tile,
    ];
    return SelectionArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 10.0;
          final columns = ((constraints.maxWidth + gap) ~/ 190)
              .clamp(1, math.min(tiles.length, 3))
              .toInt();
          return Column(
            spacing: gap,
            children: [
              for (var index = 0; index < tiles.length; index += columns)
                IntrinsicHeight(
                  child: Row(
                    spacing: gap,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var column = 0; column < columns; column++)
                        Expanded(
                          child: index + column < tiles.length
                              ? _tile(context, tiles[index + column])
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, (String, IconData, List<String>) tile) {
    final (label, icon, lines) = tile;
    return WorkspaceSurface(
      padding: const EdgeInsets.all(12),
      opacity: .48,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 5,
        children: [
          Row(
            spacing: 7,
            children: [
              Icon(icon, size: 18, color: workspaceSecondary),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          for (final line in lines) Text(line),
        ],
      ),
    );
  }
}
