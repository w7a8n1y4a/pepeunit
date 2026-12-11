import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../hive/grain.dart';
import '../../hive/hex_scene.dart';
import '../../navigation/escape.dart';
import 'workspace_page.dart';

class WorkspaceSelectOption<T extends Object> {
  const WorkspaceSelectOption(
    this.value,
    this.label, {
    this.enabled = true,
    this.indented = false,
  });

  final T value;
  final String label;
  final bool enabled;
  final bool indented;
}

class WorkspaceSelect<T extends Object> extends StatefulWidget {
  const WorkspaceSelect({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder,
    this.accent = accessColor,
    super.key,
  });

  final String label;
  final T? value;
  final List<WorkspaceSelectOption<T>> options;
  final ValueChanged<T>? onChanged;
  final String? placeholder;
  final Color accent;

  @override
  State<WorkspaceSelect<T>> createState() => _WorkspaceSelectState<T>();
}

class _WorkspaceSelectState<T extends Object>
    extends State<WorkspaceSelect<T>> {
  final _menu = MenuController();
  final _focus = FocusNode();
  final _initialEntry = GlobalKey();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_menu.isOpen) {
      _menu.close();
    } else {
      _menu.open();
    }
  }

  void _revealSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _initialEntry.currentContext;
      if (!_menu.isOpen || context == null) return;
      final entry = context.findRenderObject();
      if (entry == null) return;
      Scrollable.maybeOf(context)?.position
          .ensureVisible(entry, alignment: .35);
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.options
        .where((option) => option.value == widget.value)
        .firstOrNull;
    final first = widget.options.where((option) => option.enabled).firstOrNull;
    final focus = selected?.enabled == true ? selected : first;
    final onChanged = widget.onChanged;
    final enabled = onChanged != null && first != null;
    final label = selected?.label ?? widget.placeholder ?? widget.label;
    final style = Theme.of(context).textTheme.bodyMedium;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 240.0;
        return MenuAnchor(
          controller: _menu,
          childFocusNode: _focus,
          onOpen: _revealSelection,
          consumeOutsideTap: true,
          crossAxisUnconstrained: false,
          alignmentOffset: const Offset(0, 4),
          style: MenuStyle(
            alignment: AlignmentDirectional.bottomStart,
            backgroundColor: const WidgetStatePropertyAll(hexFill),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: const WidgetStatePropertyAll(
              BeveledRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(8)),
              ),
            ),
            side: const WidgetStatePropertyAll(
              BorderSide(color: workspaceBorder),
            ),
            minimumSize: WidgetStatePropertyAll(Size(width, 0)),
            maximumSize: WidgetStatePropertyAll(Size.fromWidth(width)),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          menuChildren: [
            SizedBox(
              width: width,
              child: EscapeTarget(
                kind: EscapeKind.close,
                onEscape: _menu.close,
                child: Stack(
                  children: [
                    Positioned.fill(child: GrainBox(tile: cellGrain)),
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final option in widget.options)
                            _entry(
                              option,
                              focus: option == focus,
                              textStyle: style,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          builder: (_, controller, _) => _trigger(
            label,
            width,
            expanded: controller.isOpen,
            enabled: enabled,
            textStyle: style,
          ),
        );
      },
    );
  }

  Widget _entry(
    WorkspaceSelectOption<T> option, {
    required bool focus,
    required TextStyle? textStyle,
  }) {
    final active = option.value == widget.value;
    final onChanged = widget.onChanged;
    return Semantics(
      key: focus ? _initialEntry : null,
      selected: active,
      child: MenuItemButton(
        onPressed: !option.enabled || onChanged == null
            ? null
            : () => onChanged(option.value),
        autofocus: focus,
        style: MenuItemButton.styleFrom(
          foregroundColor: Colors.white,
          disabledForegroundColor: workspaceSecondary,
          backgroundColor: active ? widget.accent.withValues(alpha: .18) : null,
          overlayColor: widget.accent,
          minimumSize: const Size.fromHeight(44),
          alignment: AlignmentDirectional.centerStart,
          padding: EdgeInsetsDirectional.fromSTEB(
            option.indented ? 28 : 12,
            8,
            12,
            8,
          ),
          shape: const BeveledRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(5)),
          ),
          textStyle: textStyle,
        ),
        trailingIcon: active ? const Icon(Icons.check, size: 18) : null,
        child: Text(option.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Widget _trigger(
    String label,
    double width, {
    required bool expanded,
    required bool enabled,
    required TextStyle? textStyle,
  }) => PopScope(
    canPop: !expanded,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _menu.isOpen) _menu.close();
    },
    child: CallbackShortcuts(
      bindings: enabled
          ? {const SingleActivator(LogicalKeyboardKey.arrowDown): _toggle}
          : const {},
      child: Semantics(
        label: widget.label,
        value: label == widget.label ? null : label,
        button: true,
        enabled: enabled,
        expanded: expanded,
        onTap: enabled ? _toggle : null,
        excludeSemantics: true,
        child: WorkspaceSurface(
          opacity: .76,
          color: expanded
              ? widget.accent.withValues(alpha: .75)
              : workspaceBorder,
          child: SizedBox(
            width: width,
            child: TextButton(
              focusNode: _focus,
              onPressed: enabled ? _toggle : null,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                disabledForegroundColor: hexMuted,
                overlayColor: widget.accent,
                minimumSize: const Size.fromHeight(44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: const RoundedRectangleBorder(),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: textStyle,
              ),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
