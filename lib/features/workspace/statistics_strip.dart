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

class WorkspaceStatisticsStrip extends StatefulWidget {
  const WorkspaceStatisticsStrip({
    required this.id,
    required this.tiles,
    super.key,
  });

  final String id;
  final List<StatisticsTile> tiles;

  @override
  State<WorkspaceStatisticsStrip> createState() =>
      _WorkspaceStatisticsStripState();
}

class _WorkspaceStatisticsStripState extends State<WorkspaceStatisticsStrip> {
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
    final tiles = widget.tiles;
    final scaler = MediaQuery.textScalerOf(context);
    final labelSize = scaler.scale(_labelSize);
    final tileWidth = 120 * math.max(1.0, labelSize / _labelSize);
    final minWidth = tiles.length * tileWidth + (tiles.length - 1) * _spacing;
    final height = 26 + 2 * labelSize * 1.2 + scaler.scale(_valueSize) * 1.1;

    return LayoutBuilder(
      key: ValueKey('${widget.id}-statistics'),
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
              for (final tile in tiles)
                Expanded(
                  child: WorkspaceSurface(
                    key: ValueKey('${widget.id}-stat-${tile.id}'),
                    color: tile.color.withValues(alpha: .48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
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
          ),
        );
        if (width >= minWidth) return row;
        return Scrollbar(
          key: ValueKey('${widget.id}-statistics-scrollbar'),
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
