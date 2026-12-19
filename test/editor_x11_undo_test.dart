import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/desktop/desktop_channel.dart';
import 'package:pepeunit_client/features/code/code_highlight.dart';
import 'package:pepeunit_client/features/code/code_view.dart';
import 'package:pepeunit_client/features/code/primary_text_selection.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';

void main() {
  testWidgets('catalog search copies and pastes through Linux PRIMARY', (
    tester,
  ) async {
    final changes = <String>[];
    final published = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktopChannel, (call) async {
      if (call.method == 'setPrimarySelection') {
        published.add(call.arguments as String);
      }
      return call.method == 'getPrimarySelection' ? 'sensor' : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(desktopChannel, null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => PrimaryTextSelection(child: child!),
        home: Scaffold(
          body: CatalogSearchField(
            label: 'Search',
            value: '',
            onChanged: changes.add,
          ),
        ),
      ),
    );
    final field = tester.state<EditableTextState>(find.byType(EditableText));
    expect(field.widget.focusNode.hasFocus, isFalse);
    final render = field.renderEditable;
    final caret = render.getLocalRectForCaret(const TextPosition(offset: 0));
    await tester.tapAt(
      render.localToGlobal(caret.center),
      kind: PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await tester.pump();
    expect(changes, ['sensor']);
    expect(field.widget.focusNode.hasFocus, isTrue);

    field.userUpdateTextEditingValue(
      field.textEditingValue.copyWith(
        selection: const TextSelection(baseOffset: 0, extentOffset: 6),
      ),
      SelectionChangedCause.drag,
    );
    await tester.pump();
    expect(published, ['sensor']);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('the first X11 primary paste can be undone and redone', (
    tester,
  ) async {
    const initial = 'alpha bravo\n';
    const paste = 'Привет';
    final controller = CodeController(text: initial);
    addTearDown(controller.dispose);
    final edits = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktopChannel, (call) async {
      return call.method == 'getPrimarySelection' ? paste : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(desktopChannel, null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => CodeEditor(
              controller: controller,
              layout: CodeLayout.of(
                context,
                text: controller.text,
                fontSize: 14,
                width: 600,
              ),
              onChanged: () => edits.add(controller.text),
            ),
          ),
        ),
      ),
    );
    final editor = tester.state<EditableTextState>(find.byType(EditableText));
    expect(editor.widget.focusNode.hasFocus, isFalse);
    final render = editor.renderEditable;
    final caret = render.getLocalRectForCaret(const TextPosition(offset: 6));
    await tester.tapAt(
      render.localToGlobal(caret.center),
      kind: PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await tester.pump();
    const edited = 'alpha ${paste}bravo\n';
    expect(controller.text, edited);
    expect(editor.widget.focusNode.hasFocus, isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(controller.text, initial);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, edited);
    expect(edits, [edited, initial, edited]);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
}
