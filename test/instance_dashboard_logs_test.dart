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
  for (final hasContainer in [false, true]) {
    testWidgets(
      hasContainer
          ? 'the log picker uses the inventory from the main request'
          : 'an empty inventory does not request extra logs',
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
                'containers': [if (hasContainer) 'redis'],
                'groups': [],
                'entries': [
                  if (query['source'] == 'docker')
                    for (var index = 0; index < 32; index++)
                      {
                        'timestamp': DateTime.utc(
                          2026,
                          12,
                          12,
                          6,
                          30,
                          index,
                        ).toIso8601String(),
                        'container': 'redis',
                        'message': index == 31 ? 'Redis log' : 'Entry $index',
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
        Widget dashboard({Widget? header}) => AppScope(
          model: model,
          child: MaterialApp(
            home: Scaffold(
              body: InstanceDashboardLogContent(
                window: '5m',
                scrollController: scrollController,
                scrollHeader: header,
              ),
            ),
          ),
        );
        await tester.pumpWidget(dashboard());
        await tester.pumpAndSettle();

        expect(scrollController.positions, hasLength(1));
        expect(
          find.byKey(const ValueKey('instance-log-console')),
          findsOneWidget,
        );
        expect(find.text('No matching logs'), findsOneWidget);
        expect(requests.first['source'], 'backend');
        expect(requests, hasLength(1));
        if (!hasContainer) return;

        final picker = find.byWidgetPredicate(
          (widget) =>
              widget is WorkspaceSelect<String> && widget.label == 'Container',
        );
        await tester.tap(picker);
        await tester.pumpAndSettle();
        expect(find.text('All containers'), findsNothing);
        await tester.tap(find.text('redis'));
        await tester.pumpAndSettle();
        expect(requests, hasLength(2));
        expect(requests.last['source'], 'docker');
        expect(requests.last['container'], 'redis');
        expect(requests.last['window'], '5m');
        expect(scrollController.positions, hasLength(1));
        expect(
          find.textContaining('Redis log', findRichText: true),
          findsOneWidget,
        );

        await tester.binding.setSurfaceSize(const Size(390, 450));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const heading = 'Instance monitoring controls';
        await tester.pumpWidget(dashboard(header: const Text(heading)));
        await tester.pumpAndSettle();
        expect(scrollController.positions, hasLength(1));
        final first = find.textContaining('Entry 0', findRichText: true);
        final second = find.textContaining(
          RegExp(r'Entry 1$'),
          findRichText: true,
        );
        expect(
          tester.getTopLeft(first).dy,
          lessThan(tester.getTopLeft(second).dy),
        );
        final title = find.text(heading);
        expect(title.hitTestable(), findsOneWidget);
        await tester.drag(title, const Offset(0, -180));
        await tester.pumpAndSettle();
        expect(scrollController.offset, greaterThan(0));
        expect(title.hitTestable(), findsNothing);
        expect(requests, hasLength(2));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
