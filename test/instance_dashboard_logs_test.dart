import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/network/instance_dashboard_logs.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';
import 'package:pepeunit_client/instances/instance.dart';

void main() {
  for (final legacy in [false, true]) {
    testWidgets(
      legacy
          ? 'legacy log responses discover containers once'
          : 'an empty modern inventory does not request extra logs',
      (tester) async {
        final requests = <Map<String, String>>[];
        final api = PepeunitApi(
          'https://instance.example',
          client: MockClient((request) async {
            expect(request.url.path, '/api/v1/instance/dashboard/logs');
            final query = request.url.queryParameters;
            requests.add(query);
            return http.Response(
              jsonEncode({
                if (!legacy) 'containers': [],
                'groups': [],
                'entries': [
                  if (query['source'] == 'docker')
                    {
                      'timestamp': '2026-12-12T06:30:00Z',
                      'container': 'redis',
                      'message': 'Redis log',
                    },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(api.close);
        final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
        addTearDown(model.dispose);
        model.vault.language = 'en';
        model.vault.instances.add(
          InstanceRecord(
            url: devInstanceUrl,
            token: 'token',
            role: 'Owner',
            active: true,
          ),
        );
        final scrollController = ScrollController(keepScrollOffset: false);
        addTearDown(scrollController.dispose);
        await tester.pumpWidget(
          AppScope(
            model: model,
            child: MaterialApp(
              home: Scaffold(
                body: InstanceDashboardLogContent(
                  window: '5m',
                  scrollController: scrollController,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(scrollController.positions, hasLength(1));
        expect(
          find.byKey(const ValueKey('instance-log-console')),
          findsOneWidget,
        );
        expect(find.text('No matching logs'), findsOneWidget);
        expect(requests.first['source'], 'backend');
        expect(requests, hasLength(legacy ? 2 : 1));
        if (!legacy) return;

        expect(requests[1]['source'], 'docker');
        expect(requests[1]['window'], '6h');
        expect(requests[1].containsKey('container'), isFalse);
        final picker = find.byWidgetPredicate(
          (widget) =>
              widget is WorkspaceSelect<String> && widget.label == 'Container',
        );
        await tester.tap(picker);
        await tester.pumpAndSettle();
        expect(find.text('All containers'), findsNothing);
        await tester.tap(find.text('redis'));
        await tester.pumpAndSettle();
        expect(requests, hasLength(3));
        expect(requests.last['source'], 'docker');
        expect(requests.last['container'], 'redis');
        expect(requests.last['window'], '5m');
        expect(scrollController.positions, hasLength(1));
        expect(
          find.textContaining('Redis log', findRichText: true),
          findsOneWidget,
        );
      },
    );
  }
}
