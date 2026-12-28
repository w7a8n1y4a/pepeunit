import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/main.dart';

Finder _key(String id) => find.byKey(ValueKey(id));

http.Response _profile(String name) =>
    http.Response(jsonEncode({'name': name, 'version': '1.7.0'}), 200);

Future<AppModel> _start(
  WidgetTester tester,
  Future<http.Response> Function(String) portrait, {
  String? hosted,
  String? route,
}) async {
  final platform = tester.binding.platformDispatcher;
  final reflect = GoRouter.optionURLReflectsImperativeAPIs;
  GoRouter.optionURLReflectsImperativeAPIs = true;
  addTearDown(() => GoRouter.optionURLReflectsImperativeAPIs = reflect);
  if (route != null) {
    platform.defaultRouteNameTestValue = route;
    addTearDown(platform.clearDefaultRouteNameTestValue);
  }
  tester.view.physicalSize = const Size(360, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final calls = <http.Request>[];
  final model = AppModel(
    store: MemoryVaultStore(),
    hostedUrl: () async => hosted,
    iconDisk: () async => null,
    client: MockClient((request) async {
      calls.add(request);
      if (request.url.path == instancePath) {
        return portrait(request.url.toString());
      }
      return http.Response('{}', 200);
    }),
  );
  addTearDown(() {
    model.dispose();
    for (final request in calls) {
      expect(request.headers, isNot(contains('x-auth-token')));
      expect(request.url.path, anyOf(instancePath, '$apiV1Path/error-codes'));
    }
  });
  await model.load(waitForNetwork: false);
  model.vault.language = 'ru';
  await tester.pumpWidget(
    AppScope(model: model, child: const PepeunitApp(background: false)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 150));
  expect(model.target?.url, hosted);
  expect(model.signedIn, isFalse);
  if (route == null) {
    for (final url in [mainInstanceUrl, devInstanceUrl]) {
      expect(_key('open:$url'), findsOneWidget);
    }
  }
  return model;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump();
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('a malformed instance link opens the address list', (
    tester,
  ) async {
    await _start(
      tester,
      (url) async => _profile('Ready'),
      route: '/peers/instance?url=https%3A%2F%2F%5Bbroken',
    );
    expect(find.byType(NetworkSearchPage), findsOneWidget);
    expect(_key('open:$mainInstanceUrl'), findsOneWidget);
    expect(_key('open:$devInstanceUrl'), findsOneWidget);
  });

  testWidgets('a hosted instance can be cleared before the first response', (
    tester,
  ) async {
    final slow = Completer<http.Response>();
    final model = await _start(
      tester,
      (url) async => url == mainInstanceUrl ? slow.future : _profile('Dev'),
      hosted: mainInstanceUrl,
      route: '/peers/instance?url=pepeunit.com',
    );
    expect(
      tester.widget<InstancePage>(find.byType(InstancePage)).url,
      mainInstanceUrl,
    );
    expect(_key('instance-profile-loading'), findsOneWidget);
    await _tap(tester, _key('instance-favorite'));
    expect(model.target, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NetworkSearchPage), findsOneWidget);
    await _tap(tester, _key('open:$devInstanceUrl'));
    await _tap(tester, _key('instance-favorite'));
    slow.complete(_profile('Slow'));
    await tester.pumpAndSettle();
    expect(model.target?.url, devInstanceUrl);
    expect(model.targetProfileFailure, isNull);
    expect(model.signedIn, isFalse);
  });

  testWidgets('a failed preview can be retried without picking a favorite', (
    tester,
  ) async {
    var offline = true;
    final model = await _start(tester, (url) async {
      if (url == mainInstanceUrl && offline) return http.Response('', 503);
      return _profile('Ready');
    });
    await _tap(tester, _key('open:$mainInstanceUrl'));
    final error = _key('instance-profile-error');
    expect(error, findsOneWidget);
    offline = false;
    await _tap(
      tester,
      find.descendant(of: error, matching: find.text('Повторить')),
    );
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    expect(model.portraitOf(mainInstanceUrl)?.name, 'Ready');
    expect(model.target, isNull);
  });

  testWidgets('back from a favorite shortcut returns to the list on a phone', (
    tester,
  ) async {
    final model = await _start(tester, (url) async => _profile('Ready'));
    await _tap(tester, _key('open:$mainInstanceUrl'));
    await _tap(tester, _key('instance-favorite'));
    await tester.pumpAndSettle();
    expect(model.target?.url, mainInstanceUrl);
    await _tap(tester, _key('shell-account'));
    await _tap(tester, _key('shell-instance'));
    expect(find.byType(InstancePage), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Назад'));
    expect(find.byType(NetworkSearchPage), findsOneWidget);
    await _tap(tester, _key('open:$devInstanceUrl'));
    await _tap(tester, _key('instance-favorite'));
    await tester.pumpAndSettle();
    expect(model.target?.url, devInstanceUrl);
  });

  testWidgets('a phone can change favorite before a slow instance responds', (
    tester,
  ) async {
    final slow = Completer<http.Response>();
    final model = await _start(tester, (url) async {
      if (url == mainInstanceUrl) return slow.future;
      return _profile('Development');
    });
    await _tap(tester, _key('open:$mainInstanceUrl'));
    expect(find.byType(InstancePage), findsOneWidget);
    expect(_key('instance-profile-loading'), findsOneWidget);
    final favorite = _key('instance-favorite');
    await _tap(tester, favorite);
    expect(model.target?.url, mainInstanceUrl);
    expect(model.targetProfilePending, isTrue);
    expect(_key('instance-profile-loading'), findsOneWidget);
    expect(tester.widget<CatalogButton>(favorite).onPressed, isNotNull);
    await _tap(tester, _key('shell-instance'));
    expect(find.byType(NetworkSearchPage), findsOneWidget);
    await _tap(tester, _key('open:$devInstanceUrl'));
    await _tap(tester, favorite);
    expect(model.target?.url, devInstanceUrl);
    expect(model.targetProfilePending, isFalse);
    expect(_key('instance-profile-loading'), findsNothing);
    slow.complete(http.Response('Unavailable', 503));
    await tester.pumpAndSettle();
    expect(model.target?.url, devInstanceUrl);
    expect(model.targetProfileFailure, isNull);
    expect(find.byType(CatalogError), findsNothing);
    expect(find.byType(InstancePage), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Назад'));
    expect(find.byType(NetworkSearchPage), findsOneWidget);
  });

  testWidgets('a failed instance keeps the list of alternatives available', (
    tester,
  ) async {
    final model = await _start(tester, (url) async {
      if (url == devInstanceUrl) return http.Response('Unavailable', 503);
      return _profile('Production');
    });
    await _tap(tester, _key('open:$devInstanceUrl'));
    expect(find.byType(CatalogError), findsOneWidget);
    await _tap(tester, _key('instance-favorite'));
    expect(_key('instance-profile-error'), findsOneWidget);
    await _tap(tester, _key('shell-instance'));
    expect(find.byType(NetworkSearchPage), findsOneWidget);
    await _tap(tester, _key('open:$mainInstanceUrl'));
    await _tap(tester, _key('instance-favorite'));
    await tester.pumpAndSettle();
    expect(model.target?.url, mainInstanceUrl);
    expect(model.targetProfileFailure, isNull);
    expect(model.signedIn, isFalse);
    expect(find.byType(InstancePage), findsOneWidget);
  });
}
