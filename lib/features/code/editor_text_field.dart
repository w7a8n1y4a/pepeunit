import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderEditable, RendererBinding;
import 'package:flutter/services.dart';

import '../../desktop/desktop_channel.dart';
import 'primary_selection.dart'
    if (dart.library.js_interop) 'primary_selection_web.dart';

/// A multiline editor with local edit history and X11 selection support.
class EditorTextField extends StatefulWidget {
  const EditorTextField({
    required this.controller,
    required this.onChanged,
    this.onKeyEvent,
    this.decoration = const InputDecoration(),
    this.style,
    this.strutStyle,
    this.textAlignVertical,
    this.cursorColor,
    this.inputFormatters,
    this.minLines,
    this.maxLines,
    this.maxLength,
    this.expands = false,
    this.enabled = true,
    this.readOnly = false,
    this.autocorrect = false,
    this.enableSuggestions = false,
    this.smartDashesType = SmartDashesType.disabled,
    this.smartQuotesType = SmartQuotesType.disabled,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final FocusOnKeyEventCallback? onKeyEvent;
  final InputDecoration decoration;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlignVertical? textAlignVertical;
  final Color? cursorColor;
  final List<TextInputFormatter>? inputFormatters;
  final int? minLines;
  final int? maxLines;
  final int? maxLength;
  final bool expands;
  final bool enabled;
  final bool readOnly;
  final bool autocorrect;
  final bool enableSuggestions;
  final SmartDashesType smartDashesType;
  final SmartQuotesType smartQuotesType;

  @override
  EditorTextFieldState createState() => EditorTextFieldState();
}

enum _Typing { insert, backspace, delete }

class EditorTextFieldState extends State<EditorTextField> {
  static const _historyLimit = 100;
  static const _typingInterval = Duration(milliseconds: 500);
  static final _latinLetter = RegExp(r'^[A-Za-z]$');

  final _field = GlobalKey();
  final _pointerTarget = GlobalKey();
  final _focus = FocusNode();
  final _undo = <TextEditingValue>[];
  final _redo = <TextEditingValue>[];
  late TextEditingValue _observed;
  TextEditingValue? _beforeEdit;
  TextEditingValue? _compositionStart;
  var _editVersion = 0;
  var _replaying = false;
  _Typing? _typing;
  Timer? _typingTimer;
  VoidCallback? _stopBrowserPrimaryPaste;
  String? _selection;

  FocusNode get focusNode => _focus;
  RenderEditable? get editable => _editable;

  bool get _canEdit => widget.enabled && !widget.readOnly;
  bool get _primarySelection =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  @override
  void initState() {
    super.initState();
    _observed = widget.controller.value;
    widget.controller.addListener(_onControllerChanged);
    if (kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      _stopBrowserPrimaryPaste = allowBrowserPrimaryPaste(
        isEditing: (position) => _focus.hasFocus && _containsEditor(position),
        pasteAt: (position) =>
            _containsEditor(position) ? _pasteAt(position) : null,
      );
    }
  }

  @override
  void didUpdateWidget(EditorTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _observed = widget.controller.value;
      widget.controller.addListener(_onControllerChanged);
      _clearHistory();
      _selection = null;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _typingTimer?.cancel();
    _stopBrowserPrimaryPaste?.call();
    _focus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final before = _observed;
    final current = widget.controller.value;
    _observed = current;
    _publishSelection();
    if (_replaying) return;

    if (before.text == current.text) {
      if (_beforeEdit == null && before.selection != current.selection) {
        _stopTyping();
      }
      final start = _compositionStart;
      if (_beforeEdit == null &&
          current.composing.isCollapsed &&
          start != null) {
        _compositionStart = null;
        _recordEdit(start, current, coalesce: false);
      }
      return;
    }

    _beforeEdit ??= before;
    final version = ++_editVersion;
    // A direct controller assignment does not call TextField.onChanged.
    scheduleMicrotask(() {
      if (mounted && version == _editVersion) _clearHistory();
    });
  }

  void _onChanged(String text) {
    final before = _beforeEdit;
    _beforeEdit = null;
    _editVersion++;
    if (!_replaying && before != null) {
      final current = widget.controller.value;
      if (current.composing.isCollapsed) {
        final composition = _compositionStart;
        _compositionStart = null;
        _recordEdit(
          composition ?? before,
          current,
          coalesce: composition == null,
        );
      } else {
        _compositionStart ??= before;
        _stopTyping();
      }
    }
    widget.onChanged(text);
  }

  void _clearHistory() {
    _beforeEdit = null;
    _compositionStart = null;
    _editVersion++;
    _undo.clear();
    _redo.clear();
    _stopTyping();
  }

  void _stopTyping() {
    _typing = null;
    _typingTimer?.cancel();
  }

  void _recordEdit(
    TextEditingValue before,
    TextEditingValue after, {
    required bool coalesce,
  }) {
    if (before.text == after.text) return;
    final typing = coalesce ? _typingChange(before, after) : null;
    if (typing == null || typing != _typing) _push(_undo, before);
    _redo.clear();
    _stopTyping();
    if (typing != null) {
      _typing = typing;
      _typingTimer = Timer(_typingInterval, _stopTyping);
    }
  }

  _Typing? _typingChange(TextEditingValue before, TextEditingValue after) {
    if (!before.selection.isValid ||
        !before.selection.isCollapsed ||
        !after.selection.isValid ||
        !after.selection.isCollapsed) {
      return null;
    }
    final change = after.text.length - before.text.length;
    final start = before.selection.extentOffset;
    final end = after.selection.extentOffset;
    if (change == 1 &&
        end == start + 1 &&
        after.text[start].trim().isNotEmpty) {
      return _Typing.insert;
    }
    if (change == -1 && end == start - 1) return _Typing.backspace;
    if (change == -1 && end == start) return _Typing.delete;
    return null;
  }

  void _push(List<TextEditingValue> history, TextEditingValue value) {
    if (history.length == _historyLimit) history.removeAt(0);
    history.add(
      value.copyWith(
        selection: value.selection.isValid
            ? value.selection
            : TextSelection.collapsed(offset: value.text.length),
        composing: TextRange.empty,
      ),
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!_focus.hasFocus) return KeyEventResult.ignored;
    final result = widget.onKeyEvent?.call(_focus, event);
    if (result != null && result != KeyEventResult.ignored) return result;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final command = apple && keyboard.isMetaPressed;
    if (keyboard.isAltPressed ||
        keyboard.isMetaPressed && !command ||
        keyboard.isControlPressed == command) {
      return KeyEventResult.ignored;
    }
    final z = _matchesKey(
      event,
      LogicalKeyboardKey.keyZ,
      PhysicalKeyboardKey.keyZ,
    );
    final y = _matchesKey(
      event,
      LogicalKeyboardKey.keyY,
      PhysicalKeyboardKey.keyY,
    );
    if (!z && (!y || keyboard.isShiftPressed)) {
      if (event.physicalKey == PhysicalKeyboardKey.keyV) _stopTyping();
      return KeyEventResult.ignored;
    }
    if (_canEdit) _restoreEdit(redo: y || keyboard.isShiftPressed);
    return KeyEventResult.handled;
  }

  bool _matchesKey(
    KeyEvent event,
    LogicalKeyboardKey logical,
    PhysicalKeyboardKey physical,
  ) =>
      event.logicalKey == logical ||
      (event.physicalKey == physical &&
          !_latinLetter.hasMatch(event.logicalKey.keyLabel));

  void _restoreEdit({required bool redo}) {
    _stopTyping();
    widget.controller.clearComposing();
    final from = redo ? _redo : _undo;
    final to = redo ? _undo : _redo;
    final target = _editable;
    if (from.isEmpty || target == null) return;
    _push(to, widget.controller.value);
    final value = from.removeLast();
    _replaying = true;
    try {
      target.textSelectionDelegate.userUpdateTextEditingValue(
        value,
        SelectionChangedCause.keyboard,
      );
    } finally {
      _replaying = false;
    }
  }

  Future<void> _publishSelection() async {
    if (!_primarySelection) return;
    final value = widget.controller.value;
    final selection = value.selection;
    final text = selection.isValid && !selection.isCollapsed
        ? selection.textInside(value.text)
        : null;
    if (text == _selection) return;
    _selection = text;
    if (text != null) {
      try {
        await desktopChannel.invokeMethod<void>('setPrimarySelection', text);
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
    }
  }

  RenderEditable? get _editable {
    RenderEditable? editable;
    void findEditable(RenderObject child) {
      if (child is RenderEditable) {
        editable = child;
      } else if (editable == null) {
        child.visitChildren(findEditable);
      }
    }

    _field.currentContext?.findRenderObject()?.visitChildren(findEditable);
    return editable;
  }

  bool _containsEditor(Offset position) {
    if (!_canEdit || ModalRoute.isCurrentOf(context) == false) {
      return false;
    }
    final target = _pointerTarget.currentContext?.findRenderObject();
    if (target == null || !target.attached) return false;
    final hit = HitTestResult();
    RendererBinding.instance.hitTestInView(
      hit,
      position,
      View.of(context).viewId,
    );
    return hit.path.any((entry) => entry.target == target);
  }

  // Capture the rendered caret on pointer down, before PRIMARY is delivered.
  void Function(String)? _pasteAt(Offset position) {
    final target = _editable;
    if (target == null) return null;
    final controller = widget.controller;
    final before = controller.value;
    final caret = TextSelection.fromPosition(
      target.getPositionForPoint(position),
    );
    return (text) {
      if (!mounted ||
          !target.attached ||
          !_canEdit ||
          widget.controller != controller ||
          controller.text != before.text ||
          (!kIsWeb && controller.value != before) ||
          ModalRoute.isCurrentOf(context) == false ||
          text.isEmpty) {
        return;
      }
      _focus.requestFocus();
      // On first use there is no caret yet. Undo should return to the click.
      if (!controller.selection.isValid) controller.selection = caret;
      _replace(target, controller.value, caret, text);
    };
  }

  Future<void> _pastePrimary(PointerDownEvent event) async {
    if (!_canEdit ||
        !_primarySelection ||
        event.kind != PointerDeviceKind.mouse ||
        event.buttons != kMiddleMouseButton) {
      return;
    }
    final paste = _pasteAt(event.position);
    if (paste == null) return;
    final String? text;
    try {
      text = await desktopChannel.invokeMethod<String>('getPrimarySelection');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (text != null) paste(text);
  }

  /// Inserts text at the caret or replaces the selection as an undoable edit.
  void insertText(String text, {TextSelection? selection}) {
    final target = _editable;
    if (!_canEdit || target == null || text.isEmpty) return;
    final value = widget.controller.value;
    final selected = selection ?? value.selection;
    final range = selected.isValid && selected.end <= value.text.length
        ? selected
        : TextRange.collapsed(value.text.length);
    _replace(target, value, range, text);
  }

  void _replace(
    RenderEditable target,
    TextEditingValue value,
    TextRange range,
    String text,
  ) {
    _stopTyping();
    target.textSelectionDelegate.userUpdateTextEditingValue(
      value
          .replaced(range, text)
          .copyWith(
            selection: TextSelection.collapsed(
              offset: range.start + text.length,
            ),
            composing: TextRange.empty,
          ),
      SelectionChangedCause.tap,
    );
    // A one-character paste is a separate undo step from the next keystroke.
    _stopTyping();
  }

  @override
  Widget build(BuildContext context) => SelectionContainer.disabled(
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKeyEvent,
      child: Listener(
        key: _pointerTarget,
        behavior: HitTestBehavior.translucent,
        onPointerDown: _pastePrimary,
        child: TextField(
          key: _field,
          controller: widget.controller,
          focusNode: _focus,
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          expands: widget.expands,
          maxLength: widget.maxLength,
          autocorrect: widget.autocorrect,
          enableSuggestions: widget.enableSuggestions,
          smartDashesType: widget.smartDashesType,
          smartQuotesType: widget.smartQuotesType,
          style: widget.style,
          strutStyle: widget.strutStyle,
          textAlignVertical: widget.textAlignVertical,
          cursorColor: widget.cursorColor,
          inputFormatters: widget.inputFormatters,
          decoration: widget.decoration,
          onChanged: _onChanged,
        ),
      ),
    ),
  );
}
