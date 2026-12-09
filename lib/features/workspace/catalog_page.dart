import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../account/icon_file.dart';
import '../../hive/bevel.dart';
import '../../hive/grain.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/network_view.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import 'workspace_page.dart';

const catalogPageSize = 12;
const _controlHeight = 44.0;
final _primaryButtonGrain = GrainTile(addColor, 5, seed: 23);
final _dangerButtonGrain = GrainTile(errorColor, 5, seed: 23);

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    required this.language,
    required this.title,
    required this.items,
    this.search,
    this.filters = const [],
    this.pagination,
    this.actions = const [],
    this.primaryAction,
    this.beforeResults,
    this.onBack,
    this.busy = false,
    this.failure,
    this.retry,
    super.key,
  });

  final String language;
  final String title;
  final List<CatalogCard> items;
  final Widget? search;
  final List<Widget> filters;
  final CatalogPagination? pagination;
  final List<Widget> actions;
  final Widget? primaryAction;
  final Widget? beforeResults;
  final VoidCallback? onBack;
  final bool busy;
  final String? failure;
  final VoidCallback? retry;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  var _showFilters = false;

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    final filters = widget.filters;
    final pagination = widget.pagination;
    final failure = widget.failure;
    return WorkspacePage(
      title: widget.title,
      onBack: widget.onBack,
      actions: widget.actions,
      primaryAction: widget.primaryAction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.search != null || filters.isNotEmpty || pagination != null)
            CatalogToolbar(
              search: widget.search,
              controls: [
                if (filters.isNotEmpty)
                  CatalogButton(
                    label: localized(language, 'Фильтры', 'Filters'),
                    icon: Icons.tune,
                    hint: 'catalog-filters',
                    selected: _showFilters,
                    onPressed: () => setState(() {
                      _showFilters = !_showFilters;
                    }),
                  ),
              ],
              pagination: pagination,
            ),
          if (_showFilters && filters.isNotEmpty) ...[
            const SizedBox(height: 12),
            WorkspaceSurface(
              padding: const EdgeInsets.all(14),
              child: Wrap(spacing: 24, runSpacing: 12, children: filters),
            ),
          ],
          if (widget.beforeResults case final panel?) ...[
            const SizedBox(height: 12),
            panel,
          ],
          const SizedBox(height: 16),
          if (widget.busy) ...[
            const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 12),
          ],
          if (failure != null) ...[
            CatalogError(
              language: language,
              error: failure,
              retry: widget.retry,
            ),
            const SizedBox(height: 14),
          ],
          if (widget.items.isNotEmpty)
            CatalogGrid(items: widget.items)
          else if (!widget.busy && failure == null)
            WorkspaceSurface(
              padding: const EdgeInsets.all(20),
              child: Text(
                localized(language, 'Ничего не найдено', 'No results found'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
        ],
      ),
    );
  }
}

class CatalogToolbar extends StatelessWidget {
  const CatalogToolbar({
    required this.search,
    this.controls = const [],
    this.pagination,
    super.key,
  });

  final Widget? search;
  final List<Widget> controls;
  final Widget? pagination;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final field = search;
      if (field == null || width < 440) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            ?field,
            if (controls.isNotEmpty || pagination != null)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [...controls, ?pagination],
              ),
          ],
        );
      }
      final searchShare = controls.length > 1 && pagination != null ? .36 : .42;
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: (width * searchShare).clamp(180.0, 560.0),
                child: field,
              ),
              ...controls,
            ],
          ),
          ?pagination,
        ],
      );
    },
  );
}

class CatalogGrid extends StatelessWidget {
  const CatalogGrid({required this.items, super.key});

  final List<CatalogCard> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = workspaceGridColumns(constraints.maxWidth);
      return GridView.count(
        crossAxisCount: columns,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        primary: false,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: items,
      );
    },
  );
}

class CatalogCard extends StatelessWidget {
  const CatalogCard({
    required this.title,
    required this.onTap,
    this.detail,
    this.description,
    this.detailColor,
    this.image,
    this.icon,
    this.hint,
    this.busy = false,
    super.key,
  });

  final String title;
  final String? detail;
  final String? description;
  final Color? detailColor;
  final Uint8List? image;
  final String? icon;
  final String? hint;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = detail;
    final summary = description;
    Widget buildArt(BuildContext context, BoxConstraints bounds) {
      final space = bounds.biggest.shortestSide;
      final iconSize = (space * .58).clamp(0.0, 112.0).toDouble();
      final fallback = switch (icon) {
        final asset? => SvgPicture.asset(
          asset,
          width: iconSize,
          height: iconSize,
          colorFilter: const ColorFilter.mode(hexMuted, BlendMode.srcIn),
        ),
        null => const SizedBox.shrink(),
      };
      final bytes = image;
      if (bytes == null) return fallback;
      final extent = space.clamp(0.0, iconSide.toDouble()).toDouble();
      return Image.memory(
        bytes,
        width: extent,
        height: extent,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      );
    }

    final activate = busy ? null : onTap;
    final card = Semantics(
      label: title,
      value: secondary,
      hint: summary,
      button: true,
      enabled: !busy,
      onTap: activate,
      excludeSemantics: true,
      child: WorkspaceSurface(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: activate,
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                        child: Center(child: LayoutBuilder(builder: buildArt)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (summary != null && summary.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          if (secondary != null && secondary.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              secondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: detailColor ?? hexMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (busy)
                  const Positioned(
                    top: 12,
                    right: 12,
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return hint == null
        ? card
        : HintTarget(id: hint!, title: title, color: hexMuted, child: card);
  }
}

class CatalogSearchField extends StatefulWidget {
  const CatalogSearchField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.fieldKey,
    super.key,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;

  @override
  State<CatalogSearchField> createState() => _CatalogSearchFieldState();
}

class _CatalogSearchFieldState extends State<CatalogSearchField> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(CatalogSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 560),
    child: WorkspaceSurface(
      child: TextField(
        key: widget.fieldKey,
        controller: _controller,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: widget.label,
          isCollapsed: false,
          isDense: true,
          prefixIcon: const Icon(Icons.search, size: 20),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 42,
            minHeight: _controlHeight,
          ),
          prefixIconColor: hexMuted,
          contentPadding: const EdgeInsets.only(top: 10, right: 12, bottom: 10),
          border: InputBorder.none,
        ),
      ),
    ),
  );
}

typedef CatalogChoice = ({String label, bool selected, VoidCallback onTap});

class CatalogFilterGroup extends StatelessWidget {
  const CatalogFilterGroup({
    required this.label,
    required this.choices,
    super.key,
  });

  final String label;
  final List<CatalogChoice> choices;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final choice in choices)
            CatalogButton(
              label: choice.label,
              icon: choice.selected ? Icons.check : Icons.circle_outlined,
              selected: choice.selected,
              onPressed: choice.onTap,
            ),
        ],
      ),
    ],
  );
}

class CatalogSort extends StatelessWidget {
  const CatalogSort({
    required this.language,
    required this.order,
    required this.labelOf,
    required this.onChanged,
    super.key,
  });

  final String language;
  final String order;
  final String Function(String) labelOf;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => CatalogFilterGroup(
    label: localized(language, 'Порядок', 'Sort order'),
    choices: [
      for (final value in const ['asc', 'desc'])
        (
          label: labelOf(value),
          selected: value == order,
          onTap: () => onChanged(value),
        ),
    ],
  );
}

class CatalogPagination extends StatelessWidget {
  const CatalogPagination({
    required this.language,
    required this.offset,
    required this.limit,
    required this.count,
    required this.onStep,
    this.busy = false,
    this.exactCount = true,
    super.key,
  });

  final String language;
  final int offset;
  final int limit;
  final int count;
  final ValueChanged<int> onStep;
  final bool busy;
  final bool exactCount;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _step(-1, localized(language, 'Предыдущие', 'Previous')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            exactCount
                ? pageWindowText(
                    offset: offset,
                    limit: limit,
                    count: count,
                    ofWord: localized(language, 'из', 'of'),
                  )
                : localized(
                    language,
                    'Страница ${offset ~/ limit + 1}',
                    'Page ${offset ~/ limit + 1}',
                  ),
          ),
        ),
        _step(1, localized(language, 'Следующие', 'Next')),
      ],
    ),
  );

  Widget _step(int direction, String label) {
    final back = direction < 0;
    final enabled = !busy && (back ? offset > 0 : offset + limit < count);
    return HintTarget(
      id: back ? 'page-previous' : 'page-next',
      title: label,
      color: hexMuted,
      child: IconButton(
        onPressed: enabled ? () => onStep(direction) : null,
        tooltip: label,
        icon: Icon(back ? Icons.chevron_left : Icons.chevron_right, size: 20),
        constraints: const BoxConstraints.tightFor(
          width: _controlHeight,
          height: _controlHeight,
        ),
        style: const ButtonStyle(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

class CatalogButton extends StatelessWidget {
  const CatalogButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.hint,
    this.primary = false,
    this.danger = false,
    this.selected,
    this.iconOnly = false,
    this.busy = false,
    this.semanticLabel,
    super.key,
  }) : assert(!iconOnly || icon != null);

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final String? hint;
  final bool primary;
  final bool danger;
  final bool? selected;
  final bool iconOnly;
  final bool busy;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final highlight = primary && enabled;
    final destructive = danger && enabled;
    final active = selected == true;
    final border = highlight
        ? (danger ? errorColor : addColor)
        : destructive
        ? errorColor.withValues(alpha: .58)
        : active
        ? accessColor.withValues(alpha: .64)
        : workspaceBorder;
    final foreground = highlight
        ? sceneBackground
        : destructive
        ? Color.lerp(Colors.white, errorColor, .48)!
        : active
        ? Color.lerp(Colors.white, accessColor, .18)!
        : workspaceSecondary;
    final stateColor = highlight ? sceneBackground : Colors.white;
    final accessibleLabel = semanticLabel ?? (iconOnly ? label : null);
    final leading = busy
        ? const SizedBox.square(
            dimension: 15,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : icon == null
        ? null
        : Icon(icon, size: 18);
    final button = Semantics(
      label: accessibleLabel,
      excludeSemantics: accessibleLabel != null,
      button: accessibleLabel == null ? null : true,
      enabled: accessibleLabel == null ? null : enabled,
      onTap: accessibleLabel == null ? null : onPressed,
      selected: selected,
      child: BevelFrame(
        color: border,
        radius: 8,
        width: 1,
        child: Stack(
          children: [
            Positioned.fill(
              child: GrainBox(
                key: ValueKey((highlight, danger)),
                tile: highlight
                    ? (danger ? _dangerButtonGrain : _primaryButtonGrain)
                    : cellGrain,
                opacity: highlight ? .94 : .84,
              ),
            ),
            if (active && !highlight)
              Positioned.fill(
                child: ColoredBox(color: accessColor.withValues(alpha: .16)),
              ),
            TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: foreground,
                disabledForegroundColor: hexMuted,
                overlayColor: stateColor,
                minimumSize: Size(
                  iconOnly ? _controlHeight : 0,
                  _controlHeight,
                ),
                padding: iconOnly
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: const RoundedRectangleBorder(),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.standard,
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: primary ? 17 : 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: iconOnly
                  ? leading!
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (leading != null) ...[
                          leading,
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
    final control = iconOnly
        ? Tooltip(message: label, excludeFromSemantics: true, child: button)
        : button;
    return hint == null
        ? control
        : HintTarget(id: hint!, title: label, color: border, child: control);
  }
}

class CatalogError extends StatelessWidget {
  const CatalogError({
    required this.language,
    required this.error,
    this.retry,
    super.key,
  });

  final String language;
  final String error;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final message = describeFailure(error, language);
    return WorkspaceSurface(
      color: errorColor.withValues(alpha: 0.55),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              CatalogButton(
                label: localized(language, 'Скопировать', 'Copy'),
                icon: Icons.copy,
                hint: 'button-copy',
                onPressed: () => Clipboard.setData(
                  ClipboardData(
                    text: message == error || LocalFailure.read(error) != null
                        ? message
                        : '$message\n\n$error',
                  ),
                ),
              ),
              if (retry != null)
                CatalogButton(
                  label: localized(language, 'Повторить', 'Retry'),
                  icon: Icons.refresh,
                  hint: 'catalog-retry',
                  onPressed: retry,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
