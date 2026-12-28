import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import 'workspace_page.dart';

/// Displays the data and actions supplied by a screen in rectangular panels.
class SlotPageContent extends StatelessWidget {
  const SlotPageContent({
    required this.slots,
    required this.onTap,
    required this.language,
    required this.list,
    required this.form,
    this.wrap,
    super.key,
  });

  final List<HexSlot> slots;
  final ValueChanged<String> onTap;
  final String language;
  final bool list;
  final bool form;
  final HexSlotWrap? wrap;

  @override
  Widget build(BuildContext context) {
    final errors = slots.where((slot) => slot.id == 'error');
    final entries = slots.where((slot) => slot.id != 'error');
    final pager = entries.whereType<WorkspacePageStep>();
    final controls = list
        ? entries.where(
            (slot) =>
                slot is! WorkspacePageStep &&
                (slot.body != null || _listAction(slot)),
          )
        : const <HexSlot>[];
    final results = entries.where(
      (slot) => slot is! WorkspacePageStep && !controls.contains(slot),
    );
    final card = results.where((slot) => slot.id == 'card').firstOrNull;
    final standalone = results.where(
      (slot) => slot.id == 'empty' || slot.id == 'idle',
    );
    final tiles = results
        .where(
          (slot) => slot != card && slot.id != 'empty' && slot.id != 'idle',
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final slot in errors) ...[_tile(slot), const SizedBox(height: 12)],
        if (card != null) ...[
          LayoutBuilder(
            builder: (context, bounds) => _tile(
              card,
              summary: true,
              compact: bounds.maxWidth < 480 * workspaceLabelScale(context),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (controls.isNotEmpty) ...[
          _flow(controls.toList(), cards: false),
          const SizedBox(height: 12),
        ],
        if (pager.isNotEmpty) ...[
          Align(
            alignment: Alignment.centerRight,
            child: _pager(pager.toList()),
          ),
          const SizedBox(height: 12),
        ],
        for (final slot in standalone) _tile(slot),
        if (tiles.isNotEmpty) _flow(tiles, cards: list),
      ],
    );
  }

  bool _listAction(HexSlot slot) =>
      slot.color == addColor ||
      const {
        'scan',
        'reload',
        'sync',
        'settings',
        'filters',
        'releases',
      }.contains(slot.id);

  Widget _flow(List<HexSlot> tiles, {required bool cards}) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final width = constraints.maxWidth;
      final columns = form
          ? 1
          : cards
          ? workspaceGridColumns(width)
          : (width >= 900
                ? 3
                : width >= 540
                ? 2
                : 1);
      final tileWidth = (width - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final slot in tiles)
            SizedBox(
              key: ValueKey(slot.id),
              width: tileWidth,
              child: _tile(slot, card: cards),
            ),
        ],
      );
    },
  );

  Widget _pager(List<WorkspacePageStep> steps) => WorkspaceSurface(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final step in steps.where((step) => step.previous)) _step(step),
        if (steps.first.footer case final range?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              range,
              style: const TextStyle(color: workspaceSecondary),
            ),
          ),
        for (final step in steps.where((step) => !step.previous)) _step(step),
      ],
    ),
  );

  Widget _step(WorkspacePageStep slot) => HintTarget(
    id: slot.id,
    title: slot.title,
    color: hexMuted,
    child: IconButton(
      tooltip: slot.title,
      onPressed: slot.enabled ? slot.activate : null,
      icon: Icon(slot.previous ? Icons.chevron_left : Icons.chevron_right),
    ),
  );

  Widget _tile(
    HexSlot slot, {
    bool card = false,
    bool summary = false,
    bool compact = false,
  }) {
    final activate = slot.enabled && slot.tappable && slot.body == null
        ? () => onTap(slot.id)
        : null;
    final danger = const {
      'error',
      'delete',
      'remove',
      'signout',
      'ban',
    }.contains(slot.id);
    final primary = slot.color == addColor;
    final destructive =
        activate != null &&
        (slot.id == 'delete' ||
            slot.id == 'remove' ||
            (slot.color == errorColor &&
                slot.icon == 'assets/icons/actions/trash.svg'));
    final accent = danger
        ? errorColor
        : primary
        ? addColor
        : workspaceSecondary;
    final interactive = activate != null && !slot.busy;
    final hasArt = slot.image != null || slot.icon != null;
    final title = slot.titleRight ?? slot.title;
    final values = <String>[
      if (slot.center case final text? when text.trim().isNotEmpty) text,
      if (slot.sideLeft case final text? when text.isNotEmpty) text,
      if (slot.sideRight case final text? when text.isNotEmpty) text,
      if (slot.footerLeft case final text? when text.isNotEmpty) text,
      if (slot.footer case final text? when text.isNotEmpty) text,
    ];
    final textColor = destructive ? sceneBackground : accent;
    final text = _text(slot, summary ? null : title, values, textColor);
    final content = slot.body != null
        ? _withBody(slot, title, accent)
        : card
        ? AspectRatio(
            aspectRatio: 1,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: LayoutBuilder(
                        builder: (context, box) => _art(
                          slot,
                          (box.biggest.shortestSide *
                                  (slot.image != null ? 0.94 : 0.58))
                              .clamp(0, 192)
                              .toDouble(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _text(slot, title, values, textColor, compact: true),
                ],
              ),
            ),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: summary ? 72 : 26),
              child: Row(
                children: [
                  if (hasArt || slot.busy) ...[
                    _art(slot, summary ? 64 : 24),
                    const SizedBox(width: 14),
                  ],
                  Expanded(child: text),
                  if (summary && interactive && compact)
                    IconButton(
                      onPressed: activate,
                      tooltip: localized(language, 'Обновить', 'Refresh'),
                      color: accent,
                      icon: const Icon(Icons.refresh),
                    )
                  else if (summary && interactive)
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: TextButton.icon(
                        onPressed: activate,
                        style: TextButton.styleFrom(foregroundColor: accent),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(localized(language, 'Обновить', 'Refresh')),
                      ),
                    )
                  else if (interactive && !primary && !danger && !destructive)
                    const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: workspaceSecondary,
                      ),
                    ),
                ],
              ),
            ),
          );
    final tile = HintTarget(
      id: slot.hint ?? slot.id,
      title: slot.title,
      color: slot.color,
      child: Semantics(
        button: interactive && !summary,
        enabled: slot.enabled,
        label: summary ? null : slotLabel(slot),
        value: slot.body == null && !summary ? slot.footer : null,
        excludeSemantics: slot.body == null && !summary,
        container: slot.body != null,
        explicitChildNodes: slot.body != null,
        onTap: interactive && !summary ? activate : null,
        child: WorkspaceSurface(
          color: destructive
              ? errorColor
              : primary || danger
              ? accent.withValues(alpha: 0.56)
              : null,
          grain: destructive ? workspaceDangerButtonGrain : null,
          opacity: destructive ? .94 : .84,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: interactive && !summary ? activate : null,
              canRequestFocus: interactive && !summary,
              child: Opacity(opacity: slot.enabled ? 1 : 0.54, child: content),
            ),
          ),
        ),
      ),
    );
    return wrap?.call(slot, tile) ?? tile;
  }

  Widget _withBody(HexSlot slot, String title, Color accent) {
    final body = slot.body!;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (slot.title.isNotEmpty)
            ExcludeSemantics(child: _text(slot, title, const [], accent)),
          const SizedBox(height: 8),
          if (body is WorkspaceFieldContent)
            body
          else
            Center(
              child: SizedBox(
                width: 320,
                child: AspectRatio(aspectRatio: 1.22, child: body),
              ),
            ),
        ],
      ),
    );
  }

  Widget _art(HexSlot slot, double size) {
    if (slot.busy) {
      return const SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (size <= 0) return const SizedBox.shrink();
    if (slot.image case final image?) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Image.memory(
          image,
          width: size,
          height: size,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        ),
      );
    }
    if (slot.icon case final icon?) {
      return SvgPicture.asset(icon, width: size, height: size);
    }
    return const SizedBox.shrink();
  }

  Widget _text(
    HexSlot slot,
    String? title,
    List<String> values,
    Color accent, {
    bool compact = false,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (title != null)
        Text(
          title,
          maxLines: compact ? 2 : null,
          overflow: compact ? TextOverflow.ellipsis : null,
          style: TextStyle(
            fontSize: 17,
            height: 1.15,
            fontWeight: FontWeight.w600,
            color: accent == workspaceSecondary ? slot.titleColor : accent,
          ),
        ),
      if (values.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(top: title == null ? 0 : 5),
          child: Text(
            values.join(compact ? '  ·  ' : '\n'),
            maxLines: compact ? 2 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: TextStyle(
              fontSize: 14,
              height: 1.25,
              color: accent == sceneBackground
                  ? sceneBackground
                  : workspaceSecondary,
            ),
          ),
        ),
    ],
  );
}

class WorkspacePageStep extends HexSlot {
  const WorkspacePageStep({
    required super.id,
    required super.title,
    required super.color,
    required super.q,
    required super.r,
    required this.previous,
    required this.activate,
    super.enabled,
    super.footer,
  });

  final bool previous;
  final VoidCallback? activate;
}
