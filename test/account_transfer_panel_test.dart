import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/features/account/account_action_card.dart';
import 'package:pepeunit_client/features/account/account_transfer_panel.dart';

import 'federation_fixture.dart';

void main() {
  testWidgets('without notifications only export is disabled', (tester) async {
    final files = MemoryKeyFilePort()..nextPick = Uint8List.fromList([1]);
    final fixture = FederationFixture(files: files);
    fixture.model.vault.language = 'ru';
    fixture.model.target!.notifications = false;
    fixture.replies['POST /account/import'] = (_) =>
        http.Response('{"task_uuid":"example-task"}', 202);
    await tester.pumpWidget(
      fixture.screen(
        const SingleChildScrollView(child: AccountTransferPanel()),
      ),
    );
    final download = tester.widget<AccountActionCard>(
      find.widgetWithText(AccountActionCard, 'Скачать архив'),
    );
    expect(download.hint, 'export-account');
    expect(download.onPressed, isNull);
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
    files.nextPick = archive;
    await tester.click(pick);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    final key = 'bc' * 32;
    await tester.enterText(field, key);
    await tester.pump();
    await tester.click(find.text('Импортировать'));
    expect(fixture.routes, ['POST /account/import']);
    final body = latin1.decode(fixture.requests.single.bodyBytes);
    expect(body, contains(key));
    expect(body, contains(latin1.decode(archive)));
    expect(field, findsNothing);
  });
}
