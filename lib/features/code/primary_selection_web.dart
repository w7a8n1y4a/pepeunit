import 'dart:async';
import 'dart:js_interop';
import 'dart:ui';

import 'package:web/web.dart' as web;

web.HTMLDivElement? _primaryText;

void publishBrowserPrimarySelection(String text) {
  final body = web.document.body;
  final selection = web.window.getSelection();
  if (body == null || selection == null) return;
  final proxy = _primaryText ??= web.HTMLDivElement()
    ..setAttribute('aria-hidden', 'true')
    ..style.cssText =
        'position:fixed;left:-10000px;top:0;opacity:0;'
        'pointer-events:none;user-select:text;white-space:pre';
  if (!proxy.isConnected) body.append(proxy);
  proxy.textContent = text;
  final node = proxy.firstChild;
  if (node == null) return;
  // Canvas selections have no DOM range for the browser to publish to PRIMARY.
  selection.setBaseAndExtent(node, 0, node, text.length);
}

void publishBrowserEditableSelection(
  String value,
  int start,
  int end, {
  required bool backward,
}) {
  final active = web.document.activeElement;
  final direction = backward ? 'backward' : 'forward';
  // Selecting the canvas proxy would take the selection away from the editor,
  // even when the browser has just selected the input itself for Ctrl+A.
  if (active.isA<web.HTMLInputElement>()) {
    final input = active as web.HTMLInputElement;
    if (input.value == value && input.selectionStart != null) {
      input.setSelectionRange(start, end, direction);
    }
    return;
  }
  if (active.isA<web.HTMLTextAreaElement>()) {
    final input = active as web.HTMLTextAreaElement;
    if (input.value == value) input.setSelectionRange(start, end, direction);
    return;
  }
  publishBrowserPrimarySelection(value.substring(start, end));
}

void Function() allowBrowserPrimaryPaste({
  required bool Function(Offset) isEditing,
  required void Function(String)? Function(Offset) pasteAt,
}) {
  web.HTMLTextAreaElement? proxy;
  void Function(String)? receivePrimary;
  var awaitingPaste = false;
  Timer? cleanup;

  bool isProxy(web.EventTarget? target) {
    final active = proxy;
    return active != null &&
        target != null &&
        target.isA<web.Node>() &&
        active.isSameNode(target as web.Node);
  }

  void clear() {
    receivePrimary = null;
    awaitingPaste = false;
    cleanup?.cancel();
    proxy?.remove();
    proxy = null;
  }

  final pointerDown = (web.PointerEvent event) {
    clear();
    if (event.button != 1 || event.cancelBubble) return;
    final target = event.composedPath().toDart.firstOrNull;
    if (target == null || target.isA<web.HTMLTextAreaElement>()) return;

    final position = Offset(event.clientX.toDouble(), event.clientY.toDouble());
    final receive = pasteAt(position);
    if (receive == null) return;

    // Flutter removes its textarea on blur. Put an editable target under
    // the pointer until the mouse is released so the browser can read PRIMARY.
    final field = web.HTMLTextAreaElement()
      ..tabIndex = -1
      ..setAttribute('aria-hidden', 'true');
    field.style.cssText =
        'position:fixed; width:24px; height:24px;'
        'left:${position.dx - 12}px; top:${position.dy - 12}px;'
        'opacity:0; z-index:2147483647;';
    proxy = field;
    web.document.body?.append(field);
    field.focus(web.FocusOptions(preventScroll: true));
    event.stopPropagation();
    cleanup = Timer(const Duration(seconds: 3), clear);

    receivePrimary = receive;
  }.toJS;

  final allowMouse = (web.MouseEvent event) {
    if (event.button != 1) return;
    final target = event.composedPath().toDart.firstOrNull;
    if (proxy != null) {
      if (event.type == 'mousedown') {
        // This event still targets the canvas. Keep focus on the textarea.
        event.preventDefault();
      } else {
        awaitingPaste = isProxy(target);
      }
      return;
    }
    if (!isEditing(
      Offset(event.clientX.toDouble(), event.clientY.toDouble()),
    )) {
      return;
    }
    if (target == null || !target.isA<web.HTMLTextAreaElement>()) return;

    // Let the browser paste into Flutter's existing textarea. Flutter's
    // mousedown and mouseup listeners otherwise cancel this default action.
    event.stopPropagation();
  }.toJS;

  final onPaste = (web.ClipboardEvent event) {
    final receive = receivePrimary;
    if (!awaitingPaste ||
        receive == null ||
        !isProxy(event.composedPath().toDart.firstOrNull)) {
      return;
    }
    event.preventDefault();
    event.stopPropagation();
    final text = event.clipboardData?.getData('text/plain');
    clear();
    if (text != null) receive(text);
  }.toJS;
  void onKey(web.KeyboardEvent event) => clear();

  web.window.addEventListener('pointerdown', pointerDown, true.toJS);
  web.window.addEventListener('mousedown', allowMouse, true.toJS);
  web.window.addEventListener('mouseup', allowMouse, true.toJS);
  web.window.addEventListener('paste', onPaste, true.toJS);
  final cancelOnKey = onKey.toJS;
  web.window.addEventListener('keydown', cancelOnKey, true.toJS);
  return () {
    clear();
    web.window.removeEventListener('pointerdown', pointerDown, true.toJS);
    web.window.removeEventListener('mousedown', allowMouse, true.toJS);
    web.window.removeEventListener('mouseup', allowMouse, true.toJS);
    web.window.removeEventListener('paste', onPaste, true.toJS);
    web.window.removeEventListener('keydown', cancelOnKey, true.toJS);
  };
}
