import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_shortcut.dart';
import 'package:pepeunit_client/desktop/desktop_channel.dart';
import 'package:pepeunit_client/desktop/desktop_controls.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_page.dart';
import 'package:pepeunit_client/hive/hex_scene.dart' show addColor;
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/locale/failure.dart';

const _on = DashboardControlButton(
  label: 'On',
  payload: 'primary-secret-payload',
);
const _off = DashboardControlButton(label: 'Off', payload: '0');

Dashboard _board([
  List<DashboardControlButton> buttons = const [_on, _off],
  String primary = 'primary',
]) => Dashboard(
  uuid: 'board',
  name: 'Board',
  tiles: [
    DashboardPanel(
      uuid: 'tile',
      title: 'Control',
      type: 'controls',
      x: 0,
      y: 0,
      w: 5,
      h: 3,
      control: DashboardControl(
        unitIoUuid: primary,
        mode: 'buttons',
        buttons: buttons,
      ),
    ),
  ],
);

class _ShortcutApi extends PepeunitApi {
  _ShortcutApi() : super('https://unit.example');

  Dashboard board = _board();
  Completer<Dashboard>? delayedBoard;
  bool rejectDeletion = false;
  final reads = <String>[];
  final published = <(String, String)>[];

  @override
  Future<Dashboard> readDashboard(String token, String uuid) async {
    expect(token, 'desktop-token');
    reads.add(uuid);
    final deferred = delayedBoard;
    return deferred == null ? board : await deferred.future;
  }

  @override
  Future<void> deleteDashboard(String token, String uuid) async {
    expect(token, 'desktop-token');
    expect(uuid, 'board');
    if (rejectDeletion) throw const LocalFailure('Отказано.', 'Denied.');
  }

  @override
  Future<void> publishInputMessage(
    String token,
    String io,
    String payload,
  ) async {
    expect(token, 'desktop-token');
    published.add((io, payload));
  }
}

AppModel _model(MemoryVaultStore store, _ShortcutApi api) {
  debugDefaultTargetPlatformOverride ??= TargetPlatform.linux;
  final model = AppModel(store: store, api: (_) => api);
  model.vault.instances.add(
    InstanceRecord(
      url: 'https://unit.example/api/v1/instance',
      token: 'desktop-token',
      userUuid: 'viewer',
      active: true,
    ),
  );
  addTearDown(model.dispose);
  return model;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('dashboard shortcuts survive reordering and color changes', () async {
    final store = MemoryVaultStore();
    final api = _ShortcutApi();
    final model = _model(store, api);
    final scope = model.controlScope!;
    final target = dashboardShortcutTarget('board', api.board.tiles.single, 0)!;
    await model.setDashboardShortcuts(scope, 'board', 'tile', {
      target: 'alt + control + k',
    });
    expect(model.dashboardShortcut(target), 'Ctrl+Alt+K');

    final raw = (await store.read()).encode();
    expect(raw, isNot(contains(_on.payload)));
    final restored = Vault.decode(raw).dashboardShortcuts[scope]!.single;
    expect(restored.target, target);
    expect(
      restored.shortcutId(scope),
      model.dashboardShortcuts.single.shortcutId(scope),
    );
    expect(
      restored.shortcutId('different-scope'),
      isNot(restored.shortcutId(scope)),
    );

    final colored = DashboardControlButton.fromJson({
      ..._on.toJson(),
      'color': '#236EF1',
      'linked_commands': [
        {'unit_io_uuid': 'linked', 'payload': 'linked-value'},
      ],
    });
    expect(colored.toJson(), {
      ..._on.toJson(),
      'color': '#236EF1',
      'linked_commands': [
        {'unit_io_uuid': 'linked', 'payload': 'linked-value'},
      ],
    });
    api.board = _board([_off, colored]);
    expect(dashboardShortcutTarget('board', api.board.tiles.single, 1), target);
    await model.fireBoundDashboardShortcut(scope, restored);
    expect(api.reads, ['board']);
    expect(api.published, [('primary', _on.payload)]);

    final pending = api.board.tiles.single.copyWith(
      pendingBindings: const [DashboardBindingHint(key: 'linked')],
    );
    expect(dashboardShortcutTarget('board', pending, 1), isNull);
    expect(target.resolve(api.board.copyWith(tiles: [pending])), isNull);
  });

  test(
    'changed and duplicate commands never fire through an older shortcut',
    () async {
      final api = _ShortcutApi();
      final model = _model(MemoryVaultStore(), api);
      final scope = model.controlScope!;
      final oldTarget = dashboardShortcutTarget(
        'board',
        api.board.tiles.single,
        0,
      )!;
      await model.setDashboardShortcuts(scope, 'board', 'tile', {
        oldTarget: 'Ctrl+Alt+K',
      });
      final old = model.dashboardShortcuts.single;

      api.board = _board([_on, _on, _off]);
      expect(
        dashboardShortcutTarget('board', api.board.tiles.single, 0),
        isNull,
      );
      await expectLater(
        model.fireBoundDashboardShortcut(scope, old),
        throwsA(isA<LocalFailure>()),
      );

      api.board = _board([_on, _off], 'replacement-input');
      await expectLater(
        model.fireBoundDashboardShortcut(scope, old),
        throwsA(isA<LocalFailure>()),
      );
      expect(api.published, isEmpty);

      final replacement = dashboardShortcutTarget(
        'board',
        api.board.tiles.single,
        0,
      )!;
      expect(replacement, isNot(oldTarget));
      await model.setDashboardShortcuts(scope, 'board', 'tile', {
        replacement: old.shortcut,
      });
      await model.fireBoundDashboardShortcut(scope, old);
      expect(api.reads, hasLength(2));
      await model.fireBoundDashboardShortcut(
        scope,
        model.dashboardShortcuts.single,
      );
      expect(api.published.first, ('replacement-input', _on.payload));
    },
  );

  test('removing a binding during its board read cancels dispatch', () async {
    final api = _ShortcutApi()..delayedBoard = Completer<Dashboard>();
    final model = _model(MemoryVaultStore(), api);
    final scope = model.controlScope!;
    final target = dashboardShortcutTarget('board', api.board.tiles.single, 0)!;
    await model.setDashboardShortcuts(scope, 'board', 'tile', {
      target: 'Ctrl+Alt+K',
    });
    final dispatch = model.fireBoundDashboardShortcut(
      scope,
      model.dashboardShortcuts.single,
    );
    expect(api.reads, ['board']);
    await model.setDashboardShortcuts(scope, 'board', 'tile', {});
    api.delayedBoard!.complete(api.board);
    await dispatch;
    expect(api.published, isEmpty);
    expect(model.vault.dashboardShortcuts, isEmpty);
  });

  test('profile and dashboard bindings reserve the same shortcuts', () async {
    final api = _ShortcutApi();
    final model = _model(MemoryVaultStore(), api);
    final scope = model.controlScope!;
    final target = dashboardShortcutTarget('board', api.board.tiles.single, 0)!;
    final alternative = dashboardShortcutTarget(
      'board',
      api.board.tiles.single,
      1,
    )!;
    await model.setControlShortcut('Ctrl+Alt+O');
    expect(
      () => model.checkDashboardShortcuts(scope, 'board', 'tile', {
        target: 'Ctrl+Alt+O',
      }),
      throwsA(isA<LocalFailure>()),
    );
    await expectLater(
      model.setDashboardShortcuts(scope, 'board', 'tile', {
        target: 'Ctrl+Alt+K',
        alternative: 'alt + ctrl + k',
      }),
      throwsA(isA<LocalFailure>()),
    );
    await model.setDashboardShortcuts(scope, 'board', 'tile', {
      target: 'Ctrl+Alt+K',
    });
    await expectLater(
      model.setControlShortcut('Ctrl+Alt+K'),
      throwsA(isA<LocalFailure>()),
    );
    expect(model.dashboardShortcuts, hasLength(1));
  });

  testWidgets(
    'the native plugin dispatches and highlights the matching dashboard button',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = _ShortcutApi();
      final model = _model(MemoryVaultStore(), api);
      final scope = model.controlScope!;
      final target = dashboardShortcutTarget(
        'board',
        api.board.tiles.single,
        1,
      )!;
      await model.setDashboardShortcuts(scope, 'board', 'tile', {
        target: 'Ctrl+Alt+K',
      });
      final id = model.dashboardShortcuts.single.shortcutId(scope);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final registered = Completer<void>();
      messenger.setMockMethodCallHandler(desktopChannel, (call) async {
        if (call.method == 'setup') return 'x11';
        expect(call.method, 'bindings');
        expect(call.arguments, {id: 'Ctrl+Alt+K'});
        registered.complete();
        return <String>[];
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(desktopChannel, null),
      );
      final controls = DesktopControls(
        model,
        () => fail('A dashboard shortcut must not open the window.'),
      );
      addTearDown(controls.dispose);
      await controls.start();
      await registered.future;
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: DashboardPage(uuid: 'board')),
        ),
      );
      await tester.pumpAndSettle();

      Color? buttonBorder(String label) => tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, label))
          .style!
          .side!
          .resolve({})
          ?.color;
      expect(buttonBorder('Off'), isNot(addColor));

      final sent = Completer<void>();
      await messenger.handlePlatformMessage(
        desktopChannel.name,
        desktopChannel.codec.encodeMethodCall(MethodCall('shortcut', id)),
        (_) => sent.complete(),
      );
      await sent.future;
      await tester.pumpAndSettle();
      expect(api.published, [('primary', _off.payload)]);
      expect(buttonBorder('On'), isNot(addColor));
      expect(buttonBorder('Off'), addColor);
      await tester.pump(const Duration(seconds: 1));
      expect(buttonBorder('Off'), isNot(addColor));
    },
    variant: const TargetPlatformVariant({TargetPlatform.linux}),
  );

  test('dashboard shortcuts are dormant outside native desktop', () async {
    final api = _ShortcutApi();
    final model = _model(MemoryVaultStore(), api);
    final scope = model.controlScope!;
    final target = dashboardShortcutTarget('board', api.board.tiles.single, 0)!;
    await model.setDashboardShortcuts(scope, 'board', 'tile', {
      target: 'Alt+K',
    });
    final binding = model.dashboardShortcuts.single;

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(model.dashboardShortcuts, isEmpty);
    await model.fireBoundDashboardShortcut(scope, binding);
    expect(api.reads, isEmpty);
    expect(api.published, isEmpty);
  });

  test(
    'a successful deletion frees only the deleted dashboard hotkeys',
    () async {
      final api = _ShortcutApi()..rejectDeletion = true;
      final store = MemoryVaultStore();
      final model = _model(store, api);
      final scope = model.controlScope!;
      final tile = api.board.tiles.single;
      final removed = dashboardShortcutTarget('board', tile, 0)!;
      final retained = dashboardShortcutTarget('other', tile, 0)!;
      await model.setDashboardShortcuts(scope, 'board', tile.uuid, {
        removed: 'Alt+K',
      });
      await model.setDashboardShortcuts(scope, 'other', tile.uuid, {
        retained: 'Alt+L',
      });

      await expectLater(
        model.deleteDashboard('board'),
        throwsA(isA<LocalFailure>()),
      );
      expect(model.dashboardShortcut(removed), 'Alt+K');

      api.rejectDeletion = false;
      await model.deleteDashboard('board');
      final saved = (await store.read()).dashboardShortcuts[scope]!.single;
      expect(saved.target, retained);
      expect(model.dashboardShortcut(removed), isNull);
    },
  );
}
