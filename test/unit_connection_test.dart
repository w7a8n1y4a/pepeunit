import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/units/unit_connection.dart';
import 'package:pepeunit_client/instances/instance.dart';

void main() {
  testWidgets('a conditional connection is created only after confirmation', (
    tester,
  ) async {
    final requests = <({String path, Object? body})>[];
    final api = PepeunitApi(
      'https://unit.example',
      client: MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/v1/units') {
          return http.Response(
            '{"count":2,"units":['
            '{"uuid":"sensor","name":"Sensor"},'
            '{"uuid":"relay","name":"Relay"}]}',
            200,
          );
        }
        if (path == '/api/v1/unit-io') {
          final input = request.url.queryParameters['unit_uuid'] == 'relay';
          final (id, topic, type) = input
              ? ('sink', 'Set value', 'Input')
              : ('source', 'Reading', 'Output');
          return http.Response(
            jsonEncode({
              'count': 1,
              'unit_ios': [
                {'uuid': id, 'name': topic, 'topic_name': topic, 'type': type},
              ],
            }),
            200,
          );
        }
        requests.add((path: path, body: jsonDecode(request.body)));
        if (path == '/api/v1/io-links/validate') {
          return http.Response(
            '{"compatible":true,"depends_on_value":true,"path":["reading"]}',
            200,
          );
        }
        expect(path, '/api/v1/io-links');
        return http.Response('', 201);
      }),
    );
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        userUuid: 'owner',
        token: 't',
        active: true,
      ),
    );
    var linked = false;
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => linked = await showUnitConnection(context),
              child: const Text('Open connections'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open connections'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sensor'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connection-topic:source')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Relay'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connection-topic:sink')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать связь'));
    await tester.pumpAndSettle();
    expect(linked, isFalse);
    expect(requests.map((request) => request.path), [
      '/api/v1/io-links/validate',
    ]);
    expect(find.textContaining('поля reading'), findsOneWidget);
    await tester.tap(find.text('Создать связь'));
    await tester.pumpAndSettle();
    expect(linked, isTrue);
    expect(requests.last.path, '/api/v1/io-links');
    expect(requests.last.body, {'output_uuid': 'source', 'input_uuid': 'sink'});
  });
}
