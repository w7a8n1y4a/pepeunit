import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';

import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import '../../units/pipe_language.dart';
import '../code/code_highlight.dart';
import '../code/code_view.dart';
import '../code/editor_text_field.dart';
import '../workspace/workspace_page.dart';
import 'units_chrome.dart';

/// The popup lives inside the editor so it can't cover the toolbar or follow
/// the user to another page. Its anchor is the actual wrapped, scrolled caret.
class PipeCodeField extends StatefulWidget {
  const PipeCodeField({
    required this.controller,
    required this.language,
    required this.service,
    required this.lineMessages,
    required this.onChanged,
    super.key,
  });

  final CodeController controller;
  final String language;
  final PipeLanguage service;
  final Map<int, String> lineMessages;
  final VoidCallback onChanged;

  @override
  State<PipeCodeField> createState() => PipeCodeFieldState();
}

class PipeCodeFieldState extends State<PipeCodeField> {
  final _field = GlobalKey<EditorTextFieldState>();
  final _choices = ScrollController();
  List<PipeCompletion> _items = const [];
  int _index = 0;
  Rect? _anchor;
  double _roomAbove = 0;
  double _roomBelow = 0;
  ScrollPosition? _page;
  TextEditingValue? _source;
  bool _queued = false;
  bool _manual = false;

  bool get _open => _source != null;
  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_selectionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final page = Scrollable.maybeOf(context)?.position;
    if (page != _page) {
      _page?.removeListener(_onScroll);
      _page = page;
      page?.addListener(_onScroll);
    }
    if (_open) _schedule();
  }

  void _onScroll() {
    if (_open) _schedule();
  }

  @override
  void didUpdateWidget(PipeCodeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_selectionChanged);
      widget.controller.addListener(_selectionChanged);
      _source = null;
    }
    if (_open) _schedule();
  }

  @override
  void dispose() {
    _page?.removeListener(_onScroll);
    widget.controller.removeListener(_selectionChanged);
    _choices.dispose();
    super.dispose();
  }

  void _selectionChanged() {
    if (_open && widget.controller.value != _source) _dismiss();
  }

  void _dismiss() {
    if (!_open) return;
    setState(() {
      _source = null;
      _anchor = null;
      _items = const [];
    });
  }

  void jump(int line) {
    _dismiss();
    final text = widget.controller.text;
    var start = 0;
    for (var i = 1; i < line; i++) {
      final next = text.indexOf('\n', start);
      if (next < 0) break;
      start = next + 1;
    }
    final field = _field.currentState!;
    field.focusNode.requestFocus();
    widget.controller.selection = TextSelection.collapsed(offset: start);
    _reveal();
  }

  void _reveal() {
    final target = _field.currentState?.editable;
    final selection = widget.controller.selection;
    if (target != null && target.hasSize && selection.isValid) {
      target.showOnScreen(
        rect: target.getLocalRectForCaret(selection.extent).inflate(10),
      );
    }
  }

  void suggest() {
    final field = _field.currentState!;
    field.focusNode.requestFocus();
    final controller = widget.controller;
    final selection = controller.selection;
    if (!selection.isValid || !selection.isCollapsed) {
      controller.selection = TextSelection.collapsed(
        offset: selection.isValid
            ? selection.extentOffset
            : controller.text.length,
      );
    }
    _reveal();
    _request(manual: true);
  }

  void _request({bool manual = false}) {
    final value = widget.controller.value;
    if (!value.selection.isValid ||
        !value.selection.isCollapsed ||
        !value.composing.isCollapsed) {
      _dismiss();
      return;
    }
    if (!manual &&
        value.selection.extentOffset > 0 &&
        value.text[value.selection.extentOffset - 1] == '\n') {
      _dismiss();
      return;
    }
    _manual = manual;
    _source = value;
    _index = 0;
    if (_choices.hasClients) _choices.jumpTo(0);
    _schedule();
  }

  void _schedule() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted || !_open) return;
      final field = _field.currentState;
      final editable = field?.editable;
      final box = context.findRenderObject() as RenderBox?;
      final value = widget.controller.value;
      if (editable == null ||
          box == null ||
          field?.focusNode.hasFocus != true ||
          !editable.attached ||
          !editable.hasSize ||
          value != _source) {
        _dismiss();
        return;
      }
      final caret = editable.getLocalRectForCaret(value.selection.extent);
      final anchor = caret.shift(
        editable.localToGlobal(Offset.zero, ancestor: box),
      );
      final origin = box.localToGlobal(Offset.zero);
      final view = View.of(context);
      final screenBottom =
          (view.physicalSize.height - view.viewInsets.bottom) /
          view.devicePixelRatio;
      var top = max(0.0, -origin.dy);
      var bottom = min(box.size.height, screenBottom - origin.dy);
      // On phones the editor itself can be taller than the visible portion
      // of the topic page, especially with the software keyboard open.
      final RenderObject? viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport is RenderBox) {
        final start = viewport.localToGlobal(Offset.zero).dy - origin.dy;
        top = max(top, start);
        bottom = min(bottom, start + viewport.size.height);
      }
      final above = anchor.top - top - 4;
      final below = bottom - anchor.bottom - 4;
      if (anchor.top >= bottom ||
          anchor.bottom <= top ||
          max(above, below) < 40) {
        // EditableText may still be scrolling the caret into the viewport.
        // Retain the request while it moves, without capturing arrow keys.
        if (_anchor != null) {
          setState(() {
            _anchor = null;
            _items = const [];
          });
        }
        return;
      }
      final items = widget.service.complete(
        value.text,
        value.selection.extentOffset,
        manual: _manual,
      );
      if (!_manual && items.isEmpty) {
        _dismiss();
        return;
      }
      setState(() {
        _anchor = anchor;
        _roomBelow = below;
        _roomAbove = above;
        _items = items;
        if (_index >= items.length) _index = 0;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _apply(PipeCompletion item) {
    if (_source != widget.controller.value) return _dismiss();
    _dismiss();
    final field = _field.currentState!;
    field.focusNode.requestFocus();
    field.insertText(
      item.insert,
      selection: TextSelection(baseOffset: item.start, extentOffset: item.end),
    );
    if (item.insert.trimRight().endsWith(':')) {
      _request();
    } else {
      _dismiss();
    }
  }

  double get _itemHeight => 12 + codeTextScalerOf(context).scale(14) * 2.8;

  KeyEventResult _key(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent || !widget.controller.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final kb = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (kb.isControlPressed && key == LogicalKeyboardKey.space) {
      suggest();
      return KeyEventResult.handled;
    }
    if (!_open ||
        kb.isShiftPressed ||
        kb.isAltPressed ||
        kb.isControlPressed ||
        kb.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      _dismiss();
      return KeyEventResult.handled;
    }
    if (_items.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _apply(_items[_index]);
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.arrowDown &&
        key != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
    setState(() => _index = (_index + step) % _items.length);
    if (_choices.hasClients) {
      final position = _choices.position;
      final start = _itemHeight * _index;
      final end = start + _itemHeight;
      if (start < position.pixels) {
        _choices.jumpTo(start);
      } else if (end > position.pixels + position.viewportDimension) {
        _choices.jumpTo(end - position.viewportDimension);
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (!focused) _dismiss();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<ScrollUpdateNotification>(
            onNotification: (_) {
              if (_open) _schedule();
              return false;
            },
            child: CodeEditor(
              controller: widget.controller,
              fieldKey: _field,
              layout: CodeLayout.of(
                context,
                text: widget.controller.text,
                fontSize: 14,
                width: max(1.0, constraints.maxWidth - codeBarRoom),
              ),
              onKeyEvent: _key,
              lineMessages: widget.lineMessages,
              inputFormatters: [_indent],
              onChanged: () {
                widget.onChanged();
                _request();
              },
            ),
          ),
          if (_open && _anchor != null) _popup(constraints.biggest, _anchor!),
        ],
      ),
    ),
  );

  Widget _popup(Size size, Rect caret) {
    final width = min(size.width, 408.0);
    final row = _itemHeight;
    final height = min(
      4 + row * _items.length.clamp(1, 4),
      max(_roomAbove, _roomBelow),
    );
    final down = _roomBelow >= height;
    return Positioned(
      left: caret.left.clamp(0, size.width - width),
      top: down ? caret.bottom + 4 : caret.top - 4 - height,
      width: width,
      height: height,
      child: EscapeTarget(
        kind: EscapeKind.close,
        onEscape: _dismiss,
        child: TextFieldTapRegion(
          onTapOutside: (_) => _dismiss(),
          child: ExcludeFocus(
            child: Material(
              type: MaterialType.transparency,
              child: WorkspaceSurface(
                key: const ValueKey('pipe-completions'),
                opacity: 1,
                color: workspaceSecondary,
                padding: const EdgeInsets.all(2),
                child: _items.isEmpty
                    ? Center(
                        child: Text(
                          _t(
                            'Нет подсказок в этой позиции',
                            'No suggestions here',
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _choices,
                        padding: EdgeInsets.zero,
                        itemExtent: row,
                        itemCount: _items.length,
                        itemBuilder: (_, index) =>
                            _choice(_items[index], index == _index),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _choice(PipeCompletion item, bool selected) {
    final required = _t('Обязательно', 'Required');
    final label = [
      item.label,
      if (item.isRequired) required,
      item.detail,
    ].join(' · ');
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: () => _apply(item),
      child: Tooltip(
        message: label,
        child: InkWell(
          key: ValueKey('pipe-complete-${item.label}'),
          onTap: () => _apply(item),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            color: selected ? unitPipeColor.withValues(alpha: .13) : null,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.label,
                        textScaler: codeTextScalerOf(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: codeTextStyle(
                          context,
                          13,
                          color: selected ? unitPipeColor : Colors.white,
                        ),
                      ),
                    ),
                    if (item.isRequired)
                      Text(
                        required,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFFFC580),
                        ),
                      ),
                  ],
                ),
                Text(
                  item.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: workspaceSecondary,
                    fontSize: 14,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final _indent = TextInputFormatter.withFunction((previous, next) {
  final cursor = previous.selection;
  if (!cursor.isValid ||
      !cursor.isCollapsed ||
      !next.composing.isCollapsed ||
      next.text.length != previous.text.length + 1 ||
      next.selection.extentOffset != cursor.start + 1 ||
      next.text[cursor.start] != '\n') {
    return next;
  }
  final line = previous.text.substring(0, cursor.start).split('\n').last;
  if (line.trim().isEmpty) return next;
  final spaces =
      line.length -
      line.trimLeft().length +
      (line.trimRight().endsWith(':') ? 2 : 0);
  if (spaces == 0) return next;
  final at = next.selection.extentOffset;
  return next.copyWith(
    text: next.text.replaceRange(at, at, ' ' * spaces),
    selection: TextSelection.collapsed(offset: at + spaces),
  );
});
