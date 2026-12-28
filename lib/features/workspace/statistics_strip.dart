import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'workspace_page.dart';

class StatisticsTile {
  const StatisticsTile({
    required this.id,
    required this.label,
    required this.value,
    required this.color,
    this.hint,
  });

  final String id;
  final String label;
  final String value;
  final Color color;
  final String? hint;
}

class WorkspaceStatisticsStrip extends StatelessWidget {
  const WorkspaceStatisticsStrip({
    required this.id,
    required this.tiles,
    this.minimumTileWidth = 116,
    super.key,
  });

  final String id;
  final List<StatisticsTile> tiles;
  final double minimumTileWidth;

  static const _spacing = 8.0;
  static const _labelSize = 14.0;
  static const _valueSize = 30.0;

  @override
  Widget build(BuildContext context) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    final scaler = MediaQuery.textScalerOf(context);
    final labelSize = scaler.scale(_labelSize);
    final minimumWidth =
        minimumTileWidth * math.max(1.0, labelSize / _labelSize);
    final oneRowWidth =
        tiles.length * minimumWidth + (tiles.length - 1) * _spacing;
    final height = 26 + 2 * labelSize * 1.2 + scaler.scale(_valueSize) * 1.1;

    return LayoutBuilder(
      key: ValueKey('$id-statistics'),
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : oneRowWidth;
        final columns = ((width + _spacing) / (minimumWidth + _spacing))
            .floor()
            .clamp(1, tiles.length);
        final tileWidth = (width - (columns - 1) * _spacing) / columns;
        return Wrap(
          spacing: _spacing,
          runSpacing: _spacing,
          children: [
            for (final tile in tiles)
              SizedBox(
                width: tileWidth,
                height: height,
                child: WorkspaceSurface(
                  key: ValueKey('$id-stat-${tile.id}'),
                  color: tile.color.withValues(alpha: .48),
                  padding: EdgeInsets.symmetric(
                    horizontal: tileWidth < 116 ? 7 : 12,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _label(tile.label, tile.hint),
                      FittedBox(
                        alignment: AlignmentDirectional.centerStart,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tile.value,
                          maxLines: 1,
                          style: TextStyle(
                            color: tile.color,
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
