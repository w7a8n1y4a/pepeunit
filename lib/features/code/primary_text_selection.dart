import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../desktop/desktop_channel.dart';
import '../secret_visibility.dart';
import 'editor_text_field.dart';
import 'primary_selection.dart'
    if (dart.library.js_interop) 'primary_selection_web.dart';

/// Lets ordinary Flutter text fields participate in the Linux PRIMARY selection.
class PrimaryTextSelection extends StatefulWidget {
  const PrimaryTextSelection({super.key, required this.child});

  final Widget child;

  @override
  State<PrimaryTextSelection> createState() => _PrimaryTextSelectionState();
}

class _PrimaryTextSelectionState extends State<PrimaryTextSelection> {
  TextEditingController? _controller;
  String? _selected;
  VoidCallback? _stopBrowserPaste;

  bool get _enabled => defaultTargetPlatform == TargetPlatform.linux;

  @override
  void initState() {
    super.initState();
    if (!_enabled) return;
    FocusManager.instance.addListener(_focusChanged);
    if (kIsWeb) {
      _stopBrowserPaste = allowBrowserPrimaryPaste(
        isEditing: (position) {
          final field = _fieldAt(position, View.of(context).viewId);
          return field != null &&
              !field.widget.readOnly &&
              field.widget.focusNode.hasFocus;
        },
        pasteAt: (position) => _pasteAt(position, View.of(context).viewId),
      );
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    _controller?.removeListener(_publish);
    _stopBrowserPaste?.call();
    super.dispose();
  }

  EditableTextState? _ordinaryField(EditableTextState? field) {
    if (field == null ||
        !field.mounted ||
        field.context.findAncestorStateOfType<EditorTextFieldState>() != null) {
      return null;
    }
    return field;
  }

  EditableTextState? _fieldAt(Offset position, int viewId) {
    final result = HitTestResult();
    RendererBinding.instance.hitTestInView(result, position, viewId);
    for (final entry in result.path) {
      if (entry.target case final RenderEditable render) {
        final delegate = render.textSelectionDelegate;
        if (delegate is EditableTextState) return _ordinaryField(delegate);
      }
    }
    return null;
  }

  void _focusChanged() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null || !context.mounted) {
      _watch(null);
      return;
    }
    _watch(
      _ordinaryField(context.findAncestorStateOfType<EditableTextState>()),
    );
  }

  void _watch(EditableTextState? field) {
    final controller =
        field == null ||
            field.widget.obscureText ||
            field.context.findAncestorWidgetOfExactType<SecretVisibility>() !=
                null
        ? null
        : field.widget.controller;
    if (controller == _controller) return;
    _controller?.removeListener(_publish);
    _controller = controller;
    _selected = null;
    controller?.addListener(_publish);
  }

  Future<void> _publish() async {
    final value = _controller?.value;
    if (value == null) return;
    final selection = value.selection;
    final text =
        selection.isValid &&
            !selection.isCollapsed &&
            selection.end <= value.text.length
        ? selection.textInside(value.text)
        : null;
    if (text == _selected) return;
    _selected = text;
    if (text == null) return;
    if (kIsWeb) {
      publishBrowserEditableSelection(
        value.text,
        selection.start,
        selection.end,
        backward: selection.baseOffset > selection.extentOffset,
      );
    } else {
      await _primary<void>('setPrimarySelection', text);
    }
  }

  Future<T?> _primary<T>(String method, [String? text]) async {
    try {
      return await desktopChannel.invokeMethod<T>(method, text);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void Function(String)? _pasteAt(Offset position, int viewId) {
    final field = _fieldAt(position, viewId);
    if (field == null || field.widget.readOnly) return null;
    final controller = field.widget.controller;
    final before = controller.text;
    final offset = field.renderEditable.getPositionForPoint(position).offset;
    return (text) {
      if (!field.mounted ||
          field.widget.readOnly ||
          field.widget.controller != controller ||
          controller.text != before ||
          text.isEmpty) {
        return;
      }
      field.userUpdateTextEditingValue(
        TextEditingValue(
          text: before.replaceRange(offset, offset, text),
          selection: TextSelection.collapsed(offset: offset + text.length),
        ),
        SelectionChangedCause.tap,
      );
    };
  }

  Future<void> _pointerDown(PointerDownEvent event) async {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (event.buttons == kPrimaryMouseButton) {
      final field = _fieldAt(event.position, event.viewId);
      if (field != null) _watch(field);
    } else if (!kIsWeb && event.buttons == kMiddleMouseButton) {
      final paste = _pasteAt(event.position, event.viewId);
      if (paste == null) return;
      final text = await _primary<String>('getPrimarySelection');
      if (text != null) paste(text);
    }
  }

  @override
  Widget build(BuildContext context) => _enabled
      ? Listener(onPointerDown: _pointerDown, child: widget.child)
      : widget.child;
}
