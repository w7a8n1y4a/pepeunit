import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/desktop/desktop_channel.dart';
import 'package:pepeunit_client/features/code/code_highlight.dart';
import 'package:pepeunit_client/features/code/code_view.dart';
import 'package:pepeunit_client/features/code/editor_text_field.dart';
import 'package:pepeunit_client/features/code/primary_text_selection.dart';
import 'package:pepeunit_client/features/library/search_panel.dart';
import 'package:pepeunit_client/features/line_input.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';

Future<void> _selectAll(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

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

    await _selectAll(tester);
    expect(
      field.textEditingValue.selection,
      const TextSelection(baseOffset: 0, extentOffset: 6),
    );
    expect(published, ['sensor']);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('Ctrl+A selects only the focused field and keeps it editable', (
    tester,
  ) async {
    final search = TextEditingController(text: 'about a device');
    final editor = TextEditingController(text: 'first line\nsecond line');
    final dialog = TextEditingController(text: 'dialog query');
    final dialogFocus = FocusNode();
    addTearDown(search.dispose);
    addTearDown(editor.dispose);
    addTearDown(dialog.dispose);
    addTearDown(dialogFocus.dispose);
    final published = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktopChannel, (call) async {
      if (call.method == 'setPrimarySelection') {
        published.add(call.arguments as String);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(desktopChannel, null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => PrimaryTextSelection(child: child!),
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(
                height: 200,
                width: 300,
                child: LineInput(
                  color: Colors.white,
                  controller: search,
                  leading: 'assets/icons/actions/search.svg',
                ),
              ),
              EditorTextField(
                controller: editor,
                onChanged: (_) {},
                minLines: 2,
                maxLines: 3,
              ),
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      content: QuietField(
                        controller: dialog,
                        focusNode: dialogFocus,
                        hint: 'Search',
                        size: 15,
                        onChanged: (_) {},
                        onSubmitted: (_) {},
                      ),
                    ),
                  ),
                  child: const Text('Open search'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    Finder input(TextEditingController controller) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.controller == controller,
    );
    Future<void> check(TextEditingController controller) async {
      await tester.tap(input(controller));
      await tester.pump();
      final before = controller.text;
      await _selectAll(tester);
      expect(
        controller.selection,
        TextSelection(baseOffset: 0, extentOffset: before.length),
      );
      expect(published.last, before);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(controller.text, isEmpty);
    }

    await check(search);
    await check(editor);
    await tester.tap(find.text('Open search'));
    await tester.pumpAndSettle();
    await check(dialog);
    expect(published, [
      'about a device',
      'first line\nsecond line',
      'dialog query',
    ]);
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
    expect(controller.selection, const TextSelection.collapsed(offset: 12));
    expect(editor.widget.focusNode.hasFocus, isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(controller.text, initial);
    expect(controller.selection, const TextSelection.collapsed(offset: 6));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, edited);
    expect(controller.selection, const TextSelection.collapsed(offset: 12));
    expect(edits, [edited, initial, edited]);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('a single pasted character stays separate from later typing', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'ab');
    addTearDown(controller.dispose);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktopChannel, (call) async {
      return call.method == 'getPrimarySelection' ? 'x' : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(desktopChannel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditorTextField(
            controller: controller,
            onChanged: (_) {},
            onKeyEvent: (_, event) =>
                event.logicalKey == LogicalKeyboardKey.arrowRight
                ? KeyEventResult.handled
                : KeyEventResult.ignored,
          ),
        ),
      ),
    );
    final field = tester.state<EditorTextFieldState>(
      find.byType(EditorTextField),
    );
    field.focusNode.requestFocus();
    await tester.pump();
    controller.selection = const TextSelection.collapsed(offset: 1);
    await tester.pump();
    final render = field.editable!;
    final caret = render.getLocalRectForCaret(const TextPosition(offset: 1));
    await tester.tapAt(
      render.localToGlobal(caret.center),
      kind: PointerDeviceKind.mouse,
      buttons: kMiddleMouseButton,
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(controller.selection, const TextSelection.collapsed(offset: 2));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'axyb',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    expect(controller.text, 'axb');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(controller.text, 'ab');
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  for (final (language, text) in [
    (CodeLanguage.dotenv, 'LABEL="a long room name that wraps"\nPIN=12345'),
    (CodeLanguage.yaml, 'name: a long room name that wraps\nvalue: 12345'),
  ]) {
    testWidgets('a focused $language field pastes at the clicked caret', (
      tester,
    ) async {
      final controller = CodeController(text: text, language: language);
      addTearDown(controller.dispose);
      final messenger = tester.binding.defaultBinaryMessenger;
      final edits = <String>[];
      messenger.setMockMethodCallHandler(desktopChannel, (call) async {
        return call.method == 'getPrimarySelection' ? 'XY' : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(desktopChannel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => PrimaryTextSelection(child: child!),
          home: Scaffold(
            body: SizedBox(
              width: 220,
              height: 320,
              child: EditorTextField(
                controller: controller,
                maxLines: null,
                onChanged: edits.add,
                onKeyEvent: (_, _) => KeyEventResult.ignored,
              ),
            ),
          ),
        ),
      );
      final field = tester.state<EditorTextFieldState>(
        find.byType(EditorTextField),
      );
      field.focusNode.requestFocus();
      await tester.pump();
      const previous = TextSelection(baseOffset: 5, extentOffset: 1);
      controller.selection = previous;
      await tester.pump();
      final offset = text.indexOf('345');
      final render = field.editable!;
      final caret = render.getLocalRectForCaret(TextPosition(offset: offset));
      await tester.tapAt(
        render.localToGlobal(caret.center),
        kind: PointerDeviceKind.mouse,
        buttons: kMiddleMouseButton,
      );
      await tester.pump();
      final edited = text.replaceRange(offset, offset, 'XY');
      expect(edits, [edited]);
      expect(controller.selection, TextSelection.collapsed(offset: offset + 2));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(controller.selection, TextSelection.collapsed(offset: offset + 1));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(controller.selection.textInside(controller.text), 'Y');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      expect(controller.text, text);
      expect(controller.selection, previous);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(edits, [edited, text, edited]);
      expect(controller.selection.textInside(controller.text), 'Y');
    }, variant: const TargetPlatformVariant({TargetPlatform.linux}));
  }
}
