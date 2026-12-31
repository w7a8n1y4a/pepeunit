import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/code/code_modal.dart';
import 'package:pepeunit_client/features/code/code_view.dart';
import 'package:pepeunit_client/locale/fonts.dart';

void main() {
  testWidgets(
    'changing the code font reflows rows and keeps the caret aligned',
    (tester) async {
      for (final (family, asset) in [
        ('JetBrains Mono', 'JetBrainsMono-Regular'),
        ('Inter', 'Inter'),
      ]) {
        final font = FontLoader(family)
          ..addFont(rootBundle.load('assets/fonts/$asset.ttf'));
        await font.load();
      }
      const text = 'WWWWWWWWWWWW\niiiiiiiiiiii\n\nabc\nа\nб\nв\nг\nд\nе';
      const selection = TextSelection(baseOffset: 1, extentOffset: 4);
      final controller = TextEditingController(text: text)
        ..selection = selection;
      addTearDown(controller.dispose);
      late CodeLayout layout;
      const width = 230.0;
      final editor = Builder(
        builder: (context) {
          layout = CodeLayout.of(
            context,
            text: text,
            fontSize: 18,
            width: width,
          );
          return CodeEditor(
            layout: layout,
            controller: controller,
            onChanged: () {},
          );
        },
      );
      Future<void> select(String family) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.25)),
              child: SizedBox(
                width: width + codeBarRoom,
                child: ClientFont(family: family, child: editor),
              ),
            ),
          ),
        ),
      );

      await select(defaultFontFamily);
      final mono = layout;
      expect(mono.style.fontFamily, 'JetBrains Mono');
      expect(mono.heights.first, mono.lineHeight);
      final capHeight = mono.scaler.scale(18) * fontCapHeight('JetBrains Mono');
      expect(capHeight, closeTo(18 * 1.25 * .73, .001));
      await select('Inter');
      expect(layout, isNot(same(mono)));
      expect(
        layout.scaler.scale(18) * fontCapHeight('Inter'),
        closeTo(capHeight, .001),
      );
      expect(layout.heights.first, greaterThan(layout.lineHeight * 1.5));
      expect(layout.heights[1], layout.lineHeight);
      expect(controller.selection, selection);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.style.fontFamily, 'Inter');
      expect(field.strutStyle.fontFamily, 'Inter');
      final number = tester.widget<Text>(find.text('10'));
      expect(number.style!.fontFamily, 'Inter');
      expect(number.strutStyle!.fontFamily, 'Inter');
      expect(number.textScaler, layout.scaler);
      final editable = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      expect(editable.textScaler, layout.scaler);
      final caret = editable.getLocalRectForCaret(
        const TextPosition(offset: text.length),
      );
      expect(
        editable.localToGlobal(caret.center).dy,
        closeTo(tester.getCenter(find.text('10')).dy, 2),
      );
    },
  );

  testWidgets(
    'modal controls use the UI font, code and numbers use the code font',
    (tester) async {
      final model = AppModel(store: MemoryVaultStore());
      await model.load();
      addTearDown(model.dispose);
      for (final family in [
        defaultFontFamily,
        'Fira Code',
        'OpenGost Type A',
      ]) {
        await tester.pumpWidget(
          ClientFont(
            family: family,
            child: AppScope(
              model: model,
              child: MaterialApp(
                home: Scaffold(
                  body: CodeModal(
                    title: 'Значение',
                    note: 'Note',
                    color: Colors.orange,
                    text: 'answer',
                    copy: () => 'answer',
                    onClose: () {},
                    body: (_, layout) => CodeView(layout: layout!),
                  ),
                ),
              ),
            ),
          ),
        );
        final codeFont = family == defaultFontFamily
            ? 'JetBrains Mono'
            : family;
        String? font(String value) =>
            tester.widget<Text>(find.text(value)).style?.fontFamily;
        expect(font('Значение'), family);
        expect(font('Note'), family);
        expect(font('1'), codeFont);
        final line = tester.widget<Text>(find.text('answer'));
        expect(line.textSpan!.style!.fontFamily, codeFont);
        expect(line.strutStyle!.fontFamily, codeFont);
        expect(
          line.textScaler!.scale(14) * fontCapHeight(codeFont),
          closeTo(14 * .73, .001),
        );
      }
    },
  );
}
