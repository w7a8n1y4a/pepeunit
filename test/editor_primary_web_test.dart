@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/code/primary_selection_web.dart';
import 'package:web/web.dart' as web;

void main() {
  test('a focused textarea uses the rendered click position for PRIMARY', () {
    final input = web.HTMLTextAreaElement()..value = 'first\nsecond';
    web.document.body!.append(input);
    addTearDown(() => input.remove());
    input.focus();
    input.setSelectionRange(6, 12);
    final received = <(Offset, String)>[];
    final stop = allowBrowserPrimaryPaste(
      isEditing: (_) => true,
      pasteAt: (position) =>
          (text) => received.add((position, text)),
    );
    addTearDown(stop);
    input.dispatchEvent(
      web.PointerEvent(
        'pointerdown',
        web.PointerEventInit(button: 1, clientX: 34, clientY: 28),
      ),
    );
    for (final type in ['mousedown', 'mouseup']) {
      input.dispatchEvent(
        web.MouseEvent(
          type,
          web.MouseEventInit(
            button: 1,
            cancelable: true,
            clientX: 50,
            clientY: 35,
          ),
        ),
      );
    }
    web.ClipboardEvent paste() => web.ClipboardEvent(
      'paste',
      web.ClipboardEventInit(
        cancelable: true,
        clipboardData: web.DataTransfer()..setData('text/plain', 'selected'),
      ),
    );
    final primary = paste();
    input.dispatchEvent(primary);
    expect(primary.defaultPrevented, isTrue);
    expect(received, [(const Offset(34, 28), 'selected')]);
    expect(web.document.activeElement, input);
    final keyboard = paste();
    input.dispatchEvent(keyboard);
    expect(keyboard.defaultPrevented, isFalse);
    expect(received, hasLength(1));
  });
}
