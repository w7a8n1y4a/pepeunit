import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../account/icon_file.dart';
import '../../app_scope.dart';
import '../../hive/bevel.dart';
import '../../hive/grain.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/network_view.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/browser_tab.dart';
import 'detail_layout.dart';
import 'workspace_page.dart';

const catalogPageSize = 12;
const _controlHeight = 44.0;
final _primaryButtonGrain = GrainTile(addColor, 5, seed: 23);

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    required this.language,
    required this.title,
    this.items = const [],
    this.results,
    this.search,
    this.filters = const [],
    this.pagination,
    this.actions = const [],
    this.primaryAction,
    this.compactActions,
    this.beforeResults,
    this.onBack,
    this.embedded = false,
    this.columnsForWidth,
    this.busy = false,
    this.failure,
    this.retry,
    this.emptyLabel,
    super.key,
  });

  final String language;
  final String title;
  final List<CatalogCard> items;
  final Widget? results;
  final Widget? search;
  final List<Widget> filters;
  final CatalogPagination? pagination;
  final List<Widget> actions;
  final Widget? primaryAction;
  final List<Widget>? compactActions;
  final Widget? beforeResults;
  final VoidCallback? onBack;
  final bool embedded;
  final int Function(double width)? columnsForWidth;
  final bool busy;
  final String? failure;
  final VoidCallback? retry;
  final String? emptyLabel;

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
    CatalogButton filterButton({bool iconOnly = false}) => CatalogButton(
      label: localized(language, 'Фильтры', 'Filters'),
      icon: Icons.tune,
      hint: 'catalog-filters',
      selected: _showFilters,
      iconOnly: iconOnly,
      onPressed: () => setState(() {
        _showFilters = !_showFilters;
      }),
    );
    final catalog = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (failure != null) ...[
          CatalogError(language: language, error: failure, retry: widget.retry),
          const SizedBox(height: 14),
        ],
        if (widget.search != null || filters.isNotEmpty || pagination != null)
          CatalogToolbar(
            search: widget.search,
            controls: [if (filters.isNotEmpty) filterButton()],
            compactControls: [
              if (filters.isNotEmpty) filterButton(iconOnly: true),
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
        if (widget.results case final results?)
          results
        else if (widget.items.isNotEmpty)
          CatalogGrid(
            items: widget.items,
            columnsForWidth: widget.columnsForWidth,
          )
        else if (!widget.busy && failure == null)
          WorkspaceSurface(
            padding: const EdgeInsets.all(20),
            child: Text(
              widget.emptyLabel ??
                  localized(language, 'Ничего не найдено', 'No results found'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
      ],
    );
    if (widget.embedded) return catalog;
    return WorkspacePage(
      title: widget.title,
      onBack: widget.onBack,
      actions: widget.actions,
      primaryAction: widget.primaryAction,
      compactActions: widget.compactActions,
      child: catalog,
    );
  }
}

class CatalogToolbar extends StatelessWidget {
  const CatalogToolbar({
    required this.search,
    this.controls = const [],
    this.compactControls,
    this.pagination,
    super.key,
  });

  final Widget? search;
  final List<Widget> controls;
  final List<Widget>? compactControls;
  final CatalogPagination? pagination;

  static const _spacing = 8.0;
  static const _minimumSearchWidth = 100.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final field = search;
      final compact = compactControls != null && width < 560;
      if (field == null || width < 440 || compact) {
        final buttons = compact ? compactControls! : controls;
        final actions = [...buttons, ?pagination];
        if (field != null &&
            actions.isNotEmpty &&
            (compactControls != null || controls.isEmpty)) {
          final page = pagination;
          final pageWidth = page?._compactWidth(context) ?? 0;
          final controlsWidth =
              buttons.length * _controlHeight +
              pageWidth +
              actions.length * _spacing;
          final labelSize = MediaQuery.textScalerOf(context).scale(16);
          final minimumSearchWidth =
              _minimumSearchWidth *
              (labelSize / 16).clamp(1.0, double.infinity);
          if (width - controlsWidth >= minimumSearchWidth) {
            return Row(
              spacing: _spacing,
              children: [
                Expanded(child: field),
                ...buttons,
                if (page != null)
                  SizedBox(
                    width: pageWidth,
                    child: CatalogPagination._compact(page),
                  ),
              ],
            );
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            ?field,
            if (actions.isNotEmpty)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: actions,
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

const _cardInset = 12.0;
const _cardArtworkGap = 10.0;
const _cardCaptionGap = 3.0;
const _cardTitleHeight = 1.25;
const _cardDetailHeight = 1.3;

class CatalogGrid extends StatelessWidget {
  const CatalogGrid({
    required this.items,
    this.compact = false,
    this.columnsForWidth,
    super.key,
  });

  final List<CatalogCard> items;
  final bool compact;
  final int Function(double width)? columnsForWidth;

  static const maxCompactColumns = 8;
  static const _compactGap = 10.0;

  static int compactColumns(double width) =>
      ((width + _compactGap) ~/ (120 + _compactGap))
          .clamp(1, maxCompactColumns)
          .toInt();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final gap = compact ? _compactGap : 14.0;
      final columns = compact
          ? compactColumns(width)
          : columnsForWidth?.call(width) ??
                switch (width) {
                  < 300 => 1,
                  < 480 => 2,
                  < 660 => 3,
                  < 1000 => 4,
                  < 1100 => 5,
                  _ => 6,
                };
      final cardWidth = (width - gap * (columns - 1)) / columns;
      final theme = Theme.of(context);
      final title = compact
          ? theme.textTheme.titleSmall
          : theme.textTheme.titleMedium;
      final scaler = MediaQuery.textScalerOf(context);
      final titleHeight =
          scaler.scale(title?.fontSize ?? 16) * _cardTitleHeight;
      final detailHeight =
          scaler.scale(theme.textTheme.bodySmall?.fontSize ?? 14) *
          _cardDetailHeight;
      final description = items.any(
        (item) => item.description?.isNotEmpty ?? false,
      );
      final status = items.any((item) => item.status != null);
      final detail =
          items.any((item) => item.detail?.isNotEmpty ?? false) ||
          (!status && items.any((item) => item.artwork == null));
      final artworkHeight = items.fold<double>(0, (height, item) {
        final extent =
            (cardWidth - 2 * _cardInset) / item.artworkAspectRatio +
            2 * _cardInset;
        return extent > height ? extent : height;
      });
      final grid = GridView.count(
        crossAxisCount: columns,
        crossAxisSpacing: gap,
        mainAxisSpacing: gap,
        mainAxisExtent:
            artworkHeight +
            _cardArtworkGap +
            titleHeight +
            (detail ? _cardCaptionGap + detailHeight : 0) +
            (description ? 2 * detailHeight + _cardCaptionGap : 0) +
            (status
                ? WorkspaceStatusText.compactHeight(scaler) + _cardCaptionGap
                : 0) +
            2,
        primary: false,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: items,
      );
      return compact
          ? Theme(
              data: theme.copyWith(
                textTheme: theme.textTheme.copyWith(titleMedium: title),
              ),
              child: grid,
            )
          : grid;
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
    this.status,
    this.image,
    this.artwork,
    this.artworkAspectRatio = 1,
    this.portraitInset = false,
    this.icon,
    this.hint,
    this.busy = false,
    this.location,
    super.key,
  });

  final String title;
  final String? detail;
  final String? description;
  final Color? detailColor;
  final WorkspaceStatusText? status;
  final Uint8List? image;
  final Widget? artwork;
  final double artworkAspectRatio;
  final bool portraitInset;
  final String? icon;
  final String? hint;
  final VoidCallback onTap;
  final bool busy;
  final String? location;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = detail;
    final summary = description;
    final titleStyle =
        (theme.textTheme.titleMedium ?? const TextStyle(fontSize: 16)).copyWith(
          height: _cardTitleHeight,
          fontWeight: FontWeight.w700,
        );
    final detailStyle =
        (theme.textTheme.bodySmall ?? const TextStyle(fontSize: 14)).copyWith(
          height: _cardDetailHeight,
        );
    final fallback = LayoutBuilder(
      builder: (context, bounds) {
        final asset = icon;
        if (asset == null) return const SizedBox.shrink();
        final size = (bounds.maxWidth * .56).clamp(0.0, 112.0).toDouble();
        return Center(
          child: SvgPicture.asset(
            asset,
            width: size,
            height: size,
            colorFilter: const ColorFilter.mode(hexMuted, BlendMode.srcIn),
          ),
        );
      },
    );
    final bytes = image;
    final density = MediaQuery.devicePixelRatioOf(context);
    final art =
        artwork ??
        (bytes == null
            ? fallback
            : Image.memory(
                bytes,
                scale: density,
                fit: BoxFit.scaleDown,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
              ));
    final picture = WorkspaceSurface(
      key: const ValueKey('catalog-card-artwork'),
      opacity: .48,
      child: art,
    );
    final usesPortrait = portraitInset || bytes != null;
    final cardArtwork = AspectRatio(
      aspectRatio: artworkAspectRatio,
      child: !usesPortrait
          ? picture
          : LayoutBuilder(
              builder: (context, bounds) {
                final side = (iconSide / density)
                    .clamp(0.0, bounds.maxWidth)
                    .toDouble();
                return Center(
                  child: SizedBox.square(dimension: side, child: picture),
                );
              },
            ),
    );
    final activate = busy ? null : onTap;
    final card = Semantics(
      label: title,
      value: status == null
          ? secondary
          : [
              if (secondary?.isNotEmpty == true) secondary!,
              status!.label,
            ].join(' · '),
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
                LayoutBuilder(
                  builder: (context, bounds) {
                    final inset = usesPortrait
                        ? bounds.maxWidth *
                              detailPortraitInset /
                              detailPortraitWidth
                        : _cardInset;
                    return Padding(
                      padding: EdgeInsets.all(inset),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          cardArtwork,
                          const SizedBox(height: _cardArtworkGap),
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle,
                          ),
                          if (summary != null && summary.isNotEmpty) ...[
                            const SizedBox(height: _cardCaptionGap),
                            Text(
                              summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: detailStyle,
                            ),
                          ],
                          if (secondary != null && secondary.isNotEmpty) ...[
                            const SizedBox(height: _cardCaptionGap),
                            Text(
                              secondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: detailStyle.copyWith(
                                color: detailColor ?? workspaceSecondary,
                              ),
                            ),
                          ],
                          if (status case final badge?) ...[
                            const SizedBox(height: _cardCaptionGap),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: badge,
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
                if (busy)
                  const PositionedDirectional(
                    top: _cardInset + 8,
                    end: _cardInset + 8,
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
    return BrowserTabTarget(
      location: busy ? null : location,
      child: hint == null
          ? card
          : HintTarget(id: hint!, title: title, color: hexMuted, child: card),
    );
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
    child: LayoutBuilder(
      builder: (context, bounds) {
        final theme = Theme.of(context);
        final style = theme.useMaterial3
            ? theme.textTheme.bodyLarge
            : theme.textTheme.titleMedium;
        final hintWidth = TextPainter.computeWidth(
          text: TextSpan(
            text: widget.label,
            style: style?.merge(theme.inputDecorationTheme.hintStyle),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        );
        final tight = hintWidth.ceil() + 42 + 12 > bounds.maxWidth;
        final language = tight
            ? context
                  .dependOnInheritedWidgetOfExactType<AppScope>()
                  ?.notifier
                  ?.vault
                  .language
            : null;
        return WorkspaceSurface(
          child: Semantics(
            label: language == null ? null : widget.label,
            child: TextField(
              key: widget.fieldKey,
              controller: _controller,
              onChanged: widget.onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: language != null
                    ? localized(language, 'Поиск', 'Search')
                    : widget.label,
                isCollapsed: false,
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 20),
                prefixIconConstraints: BoxConstraints(
                  minWidth: tight ? 34 : 42,
                  minHeight: _controlHeight,
                ),
                prefixIconColor: hexMuted,
                contentPadding: EdgeInsets.only(
                  top: 10,
                  right: tight ? 8 : 12,
                  bottom: 10,
                ),
                border: InputBorder.none,
              ),
            ),
          ),
        );
      },
    ),
  );
}

typedef CatalogChoice = ({String label, bool selected, VoidCallback onTap});

class CatalogFilterGroup extends StatelessWidget {
  const CatalogFilterGroup({
    required this.label,
    required this.choices,
    this.selectedColor = accessColor,
    super.key,
  });

  final String label;
  final List<CatalogChoice> choices;
  final Color selectedColor;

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
              selectedColor: selectedColor,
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
  }) : _compact = false;

  CatalogPagination._compact(CatalogPagination page)
    : language = page.language,
      offset = page.offset,
      limit = page.limit,
      count = page.count,
      onStep = page.onStep,
      busy = page.busy,
      exactCount = page.exactCount,
      _compact = true,
      super(key: page.key);

  final String language;
  final int offset;
  final int limit;
  final int count;
  final ValueChanged<int> onStep;
  final bool busy;
  final bool exactCount;
  final bool _compact;

  static const _compactStyle = TextStyle(fontSize: 14);
  static const _compactInset = 4.0;

  int get _pageSize => limit > 0 ? limit : 1;
  int get _page => offset ~/ _pageSize + 1;

  String get _compactLabel {
    if (!exactCount) return '$_page';
    if (count <= 0) return '0/0';
    final pages = (count + _pageSize - 1) ~/ _pageSize;
    return '${_page.clamp(1, pages)}/$pages';
  }

  double _compactWidth(BuildContext context) {
    var style = DefaultTextStyle.of(context).style.merge(_compactStyle);
    if (MediaQuery.boldTextOf(context)) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    final labelWidth = TextPainter.computeWidth(
      text: TextSpan(text: _compactLabel, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    return 2 * (_controlHeight + _compactInset) + labelWidth.ceil();
  }

  @override
  Widget build(BuildContext context) {
    final description = exactCount
        ? pageWindowText(
            offset: offset,
            limit: limit,
            count: count,
            ofWord: localized(language, 'из', 'of'),
          )
        : localized(language, 'Страница $_page', 'Page $_page');
    final label = Text(
      _compact ? _compactLabel : description,
      semanticsLabel: _compact ? description : null,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _compact ? _compactStyle : null,
    );
    return WorkspaceSurface(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _step(-1, localized(language, 'Предыдущие', 'Previous')),
          Flexible(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: _compact ? _compactInset : 6,
              ),
              child: _compact
                  ? Tooltip(
                      message: description,
                      excludeFromSemantics: true,
                      child: label,
                    )
                  : label,
            ),
          ),
          _step(1, localized(language, 'Следующие', 'Next')),
        ],
      ),
    );
  }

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
    this.leading,
    this.hint,
    this.primary = false,
    this.danger = false,
    this.selected,
    this.selectedColor = accessColor,
    this.iconOnly = false,
    this.padding,
    this.fullWidth = false,
    this.busy = false,
    this.semanticLabel,
    super.key,
  }) : assert(!iconOnly || icon != null || leading != null);

  final String label;
  final IconData? icon;
  final Widget? leading;
  final VoidCallback? onPressed;
  final String? hint;
  final bool primary;
  final bool danger;
  final bool? selected;
  final Color selectedColor;
  final bool iconOnly;
  final EdgeInsetsGeometry? padding;
  final bool fullWidth;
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
        ? selectedColor.withValues(alpha: .64)
        : workspaceBorder;
    final foreground = highlight
        ? sceneBackground
        : destructive
        ? Color.lerp(Colors.white, errorColor, .48)!
        : active
        ? Color.lerp(Colors.white, selectedColor, .18)!
        : workspaceSecondary;
    final stateColor = highlight ? sceneBackground : Colors.white;
    final accessibleLabel = semanticLabel ?? (iconOnly ? label : null);
    final mark = busy
        ? const SizedBox.square(
            dimension: 15,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : leading ?? (icon == null ? null : Icon(icon, size: 18));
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
          fit: fullWidth ? StackFit.passthrough : StackFit.loose,
          children: [
            Positioned.fill(
              child: GrainBox(
                key: ValueKey((highlight, danger)),
                tile: highlight
                    ? (danger
                          ? workspaceDangerButtonGrain
                          : _primaryButtonGrain)
                    : cellGrain,
                opacity: highlight ? .94 : .84,
              ),
            ),
            if (active && !highlight)
              Positioned.fill(
                child: ColoredBox(color: selectedColor.withValues(alpha: .16)),
              ),
            TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                alignment: fullWidth ? AlignmentDirectional.centerStart : null,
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
                    : padding ??
                          const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                shape: const RoundedRectangleBorder(),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.standard,
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: primary ? 17 : 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: iconOnly
                  ? mark!
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (mark != null) ...[mark, const SizedBox(width: 8)],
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
        : HintTarget(
            id: hint!,
            title: label,
            color: border,
            preferHintOnText: true,
            child: control,
          );
  }
}

class CatalogError extends StatelessWidget {
  const CatalogError({
    required this.language,
    required this.error,
    this.retry,
    this.action,
    super.key,
  });

  final String language;
  final String error;
  final VoidCallback? retry;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final message = describeFailure(error, language);
    return WorkspaceSurface(
      isError: true,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: TextStyle(color: WorkspaceStatusTone.error.color),
            ),
          ),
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
              ?action,
            ],
          ),
        ],
      ),
    );
  }
}
