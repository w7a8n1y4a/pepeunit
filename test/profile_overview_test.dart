import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/account/account_transfer_panel.dart';
import 'package:pepeunit_client/features/account/account_action_card.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/main.dart';

void main() {
  testWidgets(
    'profile only loads personal counts and names the instance for both actions',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final platform = tester.binding.platformDispatcher;
      platform.defaultRouteNameTestValue = '/people';
      addTearDown(platform.clearDefaultRouteNameTestValue);
      final calls = <http.Request>[];
      final client = MockClient((req) async {
        calls.add(req);
        final data = switch (req.url.path) {
          '/api/v1/dashboards' => {'count': 5, 'dashboards': []},
          '/api/v1/units/overview' => {
            'total': 24,
            'offline': 2,
            'update_failed': 1,
            'updates_available': 4,
            'status_needs_attention': 6,
          },
          '/api/v1/federation/links' => {'count': 38, 'links': []},
          '/api/v1/repos' => {'count': 7, 'repos': []},
          _ => null,
        };
        return http.Response(jsonEncode(data), data == null ? 404 : 200);
      });
      final target = InstanceRecord(
        url: devInstanceUrl,
        token: 'local-session',
        role: 'User',
        userUuid: 'current-user',
        active: true,
      );
      final model = AppModel(store: MemoryVaultStore(), client: client)
        ..ready = true
        ..vault = Vault(
          login: 'alex',
          publicKey: base64.encode(List.generate(32, (n) => n)),
          secretKey: 'c2FtcGxl',
          timeZone: '180',
          instances: [target],
        )
        ..dashboardTotal = 3;
      addTearDown(model.dispose);
      model.portraits[target.url] = InstancePortrait(
        url: target.url,
        version: '1.7.0',
        units: 2048,
        links: 2015,
        repos: 100,
      );
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      Future<void> select(String label) async {
        final tab = find.widgetWithText(DetailLink, label);
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
      }

      void count(String id, int value) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('profile-stat-$id')),
            matching: find.text('$value'),
          ),
          findsOneWidget,
        );
      }

      count('units', 24);
      count('links', 38);
      count('repos', 7);
      count('dashboards', 3);
      expect(calls, hasLength(3));
      for (final request in calls) {
        expect(request.url.host, 'devunit.pepeunit.com');
        expect(request.headers['x-auth-token'], 'local-session');
      }
      final repo = calls.singleWhere((r) => r.url.path.endsWith('/repos'));
      expect(repo.url.queryParameters['creator_uuid'], target.userUuid);
      expect(repo.url.queryParameters['limit'], '0');
      final links = calls.singleWhere((r) => r.url.path.endsWith('/links'));
      expect(links.url.queryParameters['status'], 'Active');
      expect(links.url.queryParameters['limit'], '0');
      await tester.tap(find.bySemanticsLabel('Обновить статистику'));
      await tester.pumpAndSettle();
      count('dashboards', 5);
      expect(calls, hasLength(7));
      for (final (label, left, right) in [
        ('Обмен профилем', 'Отправить', 'Загрузить'),
        ('Перенос аккаунта', 'Скачать архив', 'Выбрать архив'),
      ]) {
        await select(label);
        final header = find.byKey(const ValueKey('profile-instance'));
        expect(
          find.descendant(
            of: header,
            matching: find.text('devunit.pepeunit.com'),
          ),
          findsOneWidget,
        );
        final first = find.widgetWithText(AccountActionCard, left);
        final second = find.widgetWithText(AccountActionCard, right);
        expect(
          tester.getRect(header).bottom,
          lessThan(tester.getRect(first).top),
        );
        expect(
          tester.getRect(first).right,
          lessThan(tester.getRect(second).left),
        );
        expect(
          tester.widget<AccountActionCard>(first).accent,
          isNot(tester.widget<AccountActionCard>(second).accent),
        );
      }
      expect(find.byType(AccountTransferPanel), findsOneWidget);
      target.active = false;
      model.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byType(AccountTransferPanel), findsNothing);
      await select('Обзор');
      count('units', 0);
      count('links', 0);
      count('repos', 0);
      count('dashboards', 0);
      expect(calls, hasLength(7));
    },
  );
}
