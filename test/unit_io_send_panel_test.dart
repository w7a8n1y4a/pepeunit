import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/units/unit_io_send_panel.dart';
import 'package:pepeunit_client/units/unit.dart';

void main() {
  testWidgets('the editor grows with wrapped text and scrolls inside its cap', (
    tester,
  ) async {
    await _open(tester, height: 380);
    final field = find.byType(TextField);
    final send = find.text('Отправить');
    final scroll = find.descendant(
      of: field,
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scroll).position;
    final initialHeight = tester.getSize(field).height;

    await tester.enterText(field, 'pulse for three seconds ' * 3);
    await tester.pumpAndSettle();
    final wrappedHeight = tester.getSize(field).height;
    expect(wrappedHeight, greaterThan(initialHeight));
    expect(position.maxScrollExtent, 0);

    await tester.enterText(field, 'pulse\n' * 80);
    await tester.pumpAndSettle();
    expect(tester.getSize(field).height, greaterThan(wrappedHeight));
    expect(position.maxScrollExtent, greaterThan(0));
    position.jumpTo(0);
    await tester.pumpAndSettle();
    final sendPosition = tester.getCenter(send);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(field),
        scrollDelta: const Offset(0, 70),
      ),
    );
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(tester.getCenter(send), sendPosition);
    expect(send.hitTestable(), findsOneWidget);

    await tester.enterText(field, 'pulse');
    await tester.pumpAndSettle();
    expect(tester.getSize(field).height, initialHeight);
    expect(position.maxScrollExtent, 0);
  });

  testWidgets('short viewports keep Send reachable inside the panel', (
    tester,
  ) async {
    await _open(tester, height: 105);
    final send = find.text('Отправить');
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    expect(send.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _open(WidgetTester tester, {required double height}) async {
  final model = AppModel(store: MemoryVaultStore());
  addTearDown(model.dispose);
  await tester.pumpWidget(
    AppScope(
      model: model,
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              height: height,
              child: const Align(
                alignment: Alignment.topLeft,
                child: UnitIoSendPanel(
                  io: UnitIo(
                    uuid: 'io',
                    type: 'Input',
                    visibility: 'Private',
                    rewritable: true,
                    topic: 'trigger',
                    updated: '',
                    pipeActive: false,
                    created: '',
                    unitUuid: 'unit',
                    creatorUuid: 'owner',
                  ),
                  schema: UnitIoSchema(
                    yaml: 'trigger: {type: string}',
                    valueTypeYaml: 'type: string',
                    valueType: {'type': 'string'},
                    examplePayloads: {'Pulse': 'pulse'},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
