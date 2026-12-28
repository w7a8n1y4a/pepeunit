import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/features/account/account_action_card.dart';
import 'package:pepeunit_client/features/account/account_transfer_panel.dart';

import 'federation_fixture.dart';

void main() {
  testWidgets('both archive cards highlight down to their bottom edge', (
    tester,
  ) async {
    final fixture = FederationFixture();
    fixture.model.vault.language = 'ru';
    await tester.pumpWidget(
      fixture.screen(
        const SingleChildScrollView(child: AccountTransferPanel()),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final title in ['Выбрать архив', 'Скачать архив']) {
      final card = find.widgetWithText(AccountActionCard, title);
      final bounds = tester.getRect(card);
      final ink = find.descendant(of: card, matching: find.byType(InkWell));
      await mouse.moveTo(bounds.bottomCenter - const Offset(0, 3));
      await tester.pumpAndSettle();
      expect(
        tester.widget<InkWell>(ink).statesController!.value,
        contains(WidgetState.hovered),
        reason: title,
      );
      expect(tester.getRect(ink), bounds, reason: title);
    }
  });

  testWidgets('account export and import work without Telegram', (
    tester,
  ) async {
    final files = MemoryKeyFilePort()..nextPick = Uint8List.fromList([1]);
    final fixture = FederationFixture(files: files);
    fixture.model.vault.language = 'ru';
    fixture.model.target!.telegram = false;
    fixture.replies['POST /account/import'] = (_) =>
        http.Response('{"task_uuid":"example-task"}', 202);
    await tester.pumpWidget(
      fixture.screen(
        const SingleChildScrollView(child: AccountTransferPanel()),
      ),
    );
    final download = find.widgetWithText(AccountActionCard, 'Скачать архив');
    expect(tester.widget<AccountActionCard>(download).hint, 'export-account');
    final pick = find.widgetWithText(AccountActionCard, 'Выбрать архив');
    expect(tester.widget<AccountActionCard>(pick).hint, 'choose-archive');
    final field = find.byType(TextField);
    expect(field, findsNothing);
    await tester.click(pick);
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'a' * 64);
    await tester.click(find.text('Отмена'));
    expect(field, findsNothing);
    expect(fixture.requests, isEmpty);

    final archive = Uint8List.fromList([0x30, 0x82, 0xff, 0x00]);
    fixture.replies['POST /account/export'] = (_) =>
        http.Response.bytes(archive, 200);
    await tester.click(download);
    expect(files.saved, archive);
    expect(find.textContaining('Account Export Key'), findsOneWidget);
    files.nextPick = files.saved;
    await tester.click(pick);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    final key = 'bc' * 32;
    await tester.enterText(field, key);
    await tester.pump();
    await tester.click(find.text('Импортировать'));
    expect(fixture.routes, ['POST /account/export', 'POST /account/import']);
    final body = latin1.decode(fixture.requests.last.bodyBytes);
    expect(body, contains(key));
    expect(body, contains(latin1.decode(archive)));
    expect(field, findsNothing);
  });
}
