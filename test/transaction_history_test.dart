import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/billing/transactions.dart';
import 'package:pepeunit_client/features/billing/history.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

const _url = 'https://history.test/api/v1/instance';
const _entry = {
  'occurred_at': '2026-12-01T10:01:00Z',
  'user_uuid': 'account',
  'login': 'Alice',
  'amount_wei': '1000000001',
  'operation_count': 1,
};
const _receipt = {
  ..._entry,
  'tx_hash': '0xpayment',
  'chain_id': 1,
  'block_number': 42,
  'block_hash': '0xblock',
  'from_address': '0x123456789abcdef0123456789abcdef012345678',
  'to_address': '0xrecipient',
};

http.Response _page(List<Map<String, Object?>> rows, {int? total}) =>
    http.Response(
      jsonEncode({'total_count': total ?? rows.length, 'items': rows}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<void> _show(
  WidgetTester tester,
  Future<http.Response> Function(Map<String, String>) reply, {
  required bool instance,
  String language = 'en',
  double width = 970,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final model = AppModel(
    store: MemoryVaultStore(),
    client: MockClient((request) {
      expect(request.headers['x-auth-token'], 'token');
      expect(request.url.path, '/api/v1/billing/history');
      expect(request.url.queryParameters['instance'], instance.toString());
      return reply(request.url.queryParameters);
    }),
  );
  addTearDown(model.dispose);
  model.vault.language = language;
  model.vault.publicKey = 'AQID';
  model.vault.instances.add(
    InstanceRecord(
      url: _url,
      active: true,
      userUuid: 'account',
      token: 'token',
      role: instance ? 'Admin' : 'User',
    ),
  );
  model.portraits[_url] = InstancePortrait(
    url: _url,
    version: '1.8.1',
    billing: true,
  );
  await tester.pumpWidget(
    AppScope(
      model: model,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BillingHistory(instance: instance),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'admin can open sender and user groups, see unassigned ETH and page sorted results',
    (tester) async {
      final requests = <Map<String, String>>[];
      await _show(tester, (query) async {
        requests.add(query);
        if (query['kind'] == 'hours') return _page([]);
        if (query['group_by'] == 'user' && query['group'] == null) {
          return _page([
            {..._entry, 'operation_count': 2, 'group_key': 'account'},
          ]);
        }
        if (query['group_by'] == 'wallet') {
          return _page([
            {
              ..._entry,
              'user_uuid': null,
              'group_key': _receipt['from_address'],
            },
          ]);
        }
        return _page([
          _receipt,
          if (query['group'] == null)
            {
              ..._receipt,
              'user_uuid': null,
              'login': null,
              'tx_hash': '0xother',
            },
        ], total: query['group'] == null ? 15 : 1);
      }, instance: true);
      await _tap(tester, find.text('Deposits'));
      expect(find.textContaining('Unassigned'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('From'), findsOneWidget);
      expect(find.text('Amount'), findsOneWidget);
      await _tap(tester, find.text('Filters'));
      await _tap(tester, find.text('Newest first'));
      await _tap(tester, find.text('Amount ↑'));
      expect(requests.last, containsPair('order', 'asc'));
      expect(requests.last, containsPair('sort', 'amount'));
      await _tap(tester, find.byTooltip('Next'));
      expect(requests.last, containsPair('offset', '12'));
      await _tap(tester, find.text('Ungrouped'));
      await _tap(tester, find.text('By user'));
      expect(requests.last, containsPair('offset', '0'));
      expect(find.text('Transactions'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await _tap(tester, find.text('Alice'));
      expect(requests.last, containsPair('group', 'account'));
      await _tap(tester, find.textContaining('+ ≈'));
      expect(find.text('0xpayment'), findsOneWidget);
      expect(find.text('1.000000001 Gwei'), findsOneWidget);
      await _tap(tester, find.byTooltip('Back to groups'));
      expect(requests.last.containsKey('group'), isFalse);
      await _tap(tester, find.text('By user'));
      await _tap(tester, find.text('By wallet'));
      expect(requests.last, containsPair('group_by', 'wallet'));
      expect(find.text('0x123456…345678'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the compact table keeps the open payment across resizes', (
    tester,
  ) async {
    var requests = 0;
    await _show(
      tester,
      (query) async {
        requests++;
        return query['kind'] == 'deposits' ? _page([_receipt]) : _page([]);
      },
      instance: true,
      width: 720,
    );
    await _tap(tester, find.text('Deposits'));
    expect(find.text('From'), findsOneWidget);
    expect(find.text('0xpayment'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey(('1', '0xpayment'))));
    expect(find.text('0xpayment'), findsOneWidget);
    tester.view.physicalSize = const Size(320, 900);
    await tester.pumpAndSettle();
    expect(find.text('Date'), findsNothing);
    expect(find.text('0xpayment'), findsOneWidget);
    expect(find.text('1.000000001 Gwei'), findsOneWidget);
    await _tap(tester, find.byIcon(Icons.expand_less));
    expect(find.text('0xpayment'), findsNothing);
    expect(requests, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'phone shows only personal filters, drops zero charges and stale searches',
    (tester) async {
      final old = Completer<http.Response>();
      final requests = <Map<String, String>>[];
      await _show(
        tester,
        (query) async {
          requests.add(query);
          if (query['kind'] == 'hours') {
            return _page([
              {..._entry, 'amount_wei': '0'},
            ]);
          }
          if (query['search_string'] == 'first') return old.future;
          if (query['kind'] == 'bonuses') {
            return _page([
              {..._entry, 'amount_wei': '-5000000000'},
            ]);
          }
          return _page([_receipt]);
        },
        instance: false,
        language: 'ru',
        width: 320,
      );
      expect(find.text('Нет операций'), findsOneWidget);
      await _tap(tester, find.byTooltip('Фильтры'));
      final select = tester.widget<WorkspaceSelect<TransactionGroup>>(
        find.byType(WorkspaceSelect<TransactionGroup>),
      );
      expect(select.options.map((o) => o.value), [
        TransactionGroup.none,
        TransactionGroup.day,
      ]);
      await _tap(tester, find.text('Пополнения'));
      await tester.enterText(find.byType(TextField), 'first');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.enterText(find.byType(TextField), '0xpayment');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      old.complete(_page([]));
      await tester.pumpAndSettle();
      expect(requests.last, containsPair('search_string', '0xpayment'));
      expect(
        find.byWidgetPredicate((w) => w is Text && w.data == '0xpayment'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Бонусы'));
      expect(find.text('− 5 Gwei'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
