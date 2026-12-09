import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/workspace/entity_search_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_view.dart';

void main() {
  testWidgets('a phone opens search and selects an instance from the header', (
    tester,
  ) async {
    _size(tester, const Size(360, 800));
    final model = _SearchModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('shell-search')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('entity-search-field'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'devunit');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('devunit.pepeunit.com'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выбрать инстанс').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('devunit.pepeunit.com').last);
    await tester.pumpAndSettle();
    expect(model.target?.url, devInstanceUrl);
    expect(find.byType(EntitySearchPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('global search discards replies from a previous query', (
    tester,
  ) async {
    _size(tester, const Size(1366, 850));
    final model = _SearchModel();
    model.vault.instances.add(
      InstanceRecord(
        url: mainInstanceUrl,
        userUuid: 'member',
        token: 'test-token',
        active: true,
      ),
    );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final search = find.byType(EntitySearchPage);
    final field = find.byKey(const ValueKey('entity-search-field'));
    await tester.tap(
      find.descendant(of: search, matching: find.text('Аппараты')),
    );
    await tester.enterText(field, 'old');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(field, 'latest');
    await tester.pump(const Duration(milliseconds: 350));

    model.complete('latest');
    await tester.pumpAndSettle();
    model.complete('old');
    await tester.pumpAndSettle();

    expect(find.text('latest'), findsWidgets);
    expect(find.text('old'), findsNothing);
    expect(model.requests.keys, ['old', 'latest']);
    expect(model.unitQuery.text, isEmpty);
    expect(model.unitQuery.owner, 'mine');
    expect(GoRouter.of(tester.element(search)).state.uri.path, '/search');
  });
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _SearchModel extends AppModel {
  _SearchModel() : super(store: MemoryVaultStore());

  final requests = <String, Completer<({int count, List<Unit> units})>>{};

  @override
  Future<void> refreshTarget() async {}

  @override
  Future<({int count, List<Unit> units})> listUnits({
    required int offset,
    required int limit,
    UnitQuery? query,
    String? creatorUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) {
    expect(query!.owner, 'all');
    final request = Completer<({int count, List<Unit> units})>();
    requests[query.text] = request;
    return request.future;
  }

  void complete(String name) => requests[name]!.complete((
    count: 1,
    units: [
      Unit(
        uuid: name,
        name: name,
        iconUuid: '',
        visibility: 'Public',
        created: '',
        auto: false,
        branch: '',
        updated: '',
        creatorUuid: 'member',
        repoUuid: 'repo',
      ),
    ],
  ));
}
