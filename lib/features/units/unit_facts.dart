import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../locale/languages.dart';
import '../../registry/repo.dart';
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
    final versions = updateLines(unit, language);
    final status = firmwareStatusLabel(language, unit.firmwareStatus);
    final statusError = unit.firmwareError?.trim() ?? '';
    final lastUpdate = shortStamp(unit.firmwareAt);
    final statusLines = [
      if (lastUpdate != '—') lastUpdate,
      if (statusError.isNotEmpty) statusError,
    ];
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
      if (versions.isNotEmpty)
        _tile(
          context,
          localized(language, 'Прошивка', 'Firmware'),
          Icons.developer_board_outlined,
          versions,
        ),
      if (status != '—' || statusLines.isNotEmpty)
        _tile(
          context,
          localized(language, 'Последнее обновление', 'Latest update'),
          Icons.system_update_alt,
          statusLines,
          status: status == '—'
              ? null
              : WorkspaceStatus(
                  label: status,
                  tone: WorkspaceStatusTone.fromResult(unit.firmwareStatus),
                ),
        ),
      for (final tile in telemetry)
        if (tile.$3.singleOrNull != '—')
          _tile(context, tile.$1, tile.$2, tile.$3),
    ];
    if (tiles.isEmpty) {
      return Text(
        localized(
          language,
          'Данных о состоянии пока нет.',
          'No unit status available yet.',
        ),
        style: const TextStyle(color: workspaceSecondary),
      );
    }
    return SelectionArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 14.0;
          final columns = ((constraints.maxWidth + gap) ~/ 212)
              .clamp(1, math.min(tiles.length, 3))
              .toInt();
          final width = (constraints.maxWidth - (columns - 1) * gap) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final tile in tiles) SizedBox(width: width, child: tile),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    String label,
    IconData icon,
    List<String> lines, {
    WorkspaceStatus? status,
  }) => WorkspaceSurface(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Row(
          spacing: 7,
          children: [
            Icon(
              icon,
              size: 20,
              color: status?.tone.color ?? workspaceSecondary,
            ),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        ?status,
        for (final line in lines) Text(line),
      ],
    ),
  );
}
