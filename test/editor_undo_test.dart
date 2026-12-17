import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/code/code_view.dart';
import 'package:pepeunit_client/features/code/editor_text_field.dart';

Future<void> shortcut(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  PhysicalKeyboardKey? physicalKey,
  String? platform,
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key, physicalKey: physicalKey, platform: platform);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

TextEditingValue value(String text, [int? caret]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: caret ?? text.length),
);

void main() {
  testWidgets('rapid typing in code undoes and redoes immediately', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'before');
    addTearDown(controller.dispose);
    final changed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: controller,
            builder: (context, _) => CodeEditor(
              controller: controller,
              layout: CodeLayout.of(
                context,
                text: controller.text,
                fontSize: 14,
                width: 700,
              ),
              onChanged: () => changed.add(controller.text),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    controller.selection = const TextSelection.collapsed(offset: 2);
    tester.testTextInput.updateEditingValue(value('beafore', 3));
    await tester.pump();
    tester.testTextInput.updateEditingValue(value('beabfore', 4));
    await tester.pump();
    tester.testTextInput.updateEditingValue(value('beabcfore', 5));
    await tester.pump();

    await shortcut(tester, LogicalKeyboardKey.keyZ);
    expect(controller.value, value('before', 2));
    controller.selection = const TextSelection.collapsed(offset: 1);
    await shortcut(tester, LogicalKeyboardKey.keyY);
    expect(controller.value, value('beabcfore', 5));
    expect(changed, [
      'beafore',
      'beabfore',
      'beabcfore',
      'before',
      'beabcfore',
    ]);
  });

  testWidgets(
    'selection replacement uses the keyboard layout and branches history',
    (tester) async {
      final controller = TextEditingController(text: 'old message');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EditorTextField(controller: controller, onChanged: (_) {}),
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      const selection = TextSelection(baseOffset: 0, extentOffset: 3);
      controller.selection = selection;
      tester.testTextInput.updateEditingValue(value('новое message', 5));
      await tester.pump();

      const cyrillicYa = LogicalKeyboardKey(0x044f);
      await shortcut(
        tester,
        cyrillicYa,
        physicalKey: PhysicalKeyboardKey.keyZ,
        platform: 'web',
      );
      expect(controller.text, 'old message');
      expect(controller.selection, selection);
      await shortcut(
        tester,
        cyrillicYa,
        physicalKey: PhysicalKeyboardKey.keyZ,
        platform: 'web',
        shift: true,
      );
      expect(controller.value, value('новое message', 5));
      await shortcut(tester, LogicalKeyboardKey.keyZ);
      tester.testTextInput.updateEditingValue(value('replacement message', 11));
      await tester.pump();
      await shortcut(tester, LogicalKeyboardKey.keyY);
      expect(controller.text, 'replacement message');
    },
  );

  testWidgets('loading another draft starts a fresh history', (tester) async {
    final controller = TextEditingController(text: 'first');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditorTextField(controller: controller, onChanged: (_) {}),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    tester.testTextInput.updateEditingValue(value('edited first'));
    await tester.pump();
    controller.value = value('second');
    await tester.pump();

    await shortcut(tester, LogicalKeyboardKey.keyZ);
    expect(controller.text, 'second');
    tester.testTextInput.updateEditingValue(value('edited second'));
    await tester.pump();
    await shortcut(tester, LogicalKeyboardKey.keyZ);
    expect(controller.text, 'second');
  });

  testWidgets('undo cannot change a focused read-only editor', (tester) async {
    final controller = TextEditingController(text: 'before');
    final locked = ValueNotifier(false);
    addTearDown(controller.dispose);
    addTearDown(locked.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: locked,
            builder: (_, readOnly, _) => EditorTextField(
              controller: controller,
              readOnly: readOnly,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump(const Duration(milliseconds: 600));
    tester.testTextInput.updateEditingValue(value('after'));
    await tester.pump(const Duration(milliseconds: 600));
    locked.value = true;
    await tester.pump();
    await shortcut(tester, LogicalKeyboardKey.keyZ);
    expect(controller.text, 'after');

    locked.value = false;
    await tester.pump();
    await shortcut(tester, LogicalKeyboardKey.keyZ);
    expect(controller.text, 'before');
  });
}
