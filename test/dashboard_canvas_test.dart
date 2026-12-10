import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_canvas.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_page.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/units/unit.dart';

void main() {
  test('default placement balances the shape of the viewport', () {
    const tile = DashboardPanel(
      uuid: 'first',
      title: 'First',
      type: 'stat',
      x: -4,
      y: -2,
      w: 8,
      h: 5,
    );
    final wide = nextDashboardTile([tile], viewportAspectRatio: 2);
    final portrait = nextDashboardTile([tile], viewportAspectRatio: .65);
    expect(wide.y, equals(tile.y));
    expect((wide.x - tile.x).abs(), tile.w);
    expect(portrait.x, equals(tile.x));
    expect((portrait.y - tile.y).abs(), tile.h);
  });

  testWidgets('wheel shortcuts transform the canvas over scrollable tiles', (
    tester,
  ) async {
    final canvas = GlobalKey<DashboardCanvasState>();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    const first = DashboardPanel(
      uuid: 'first',
      title: 'Log',
      type: 'logs',
      x: -7,
      y: -3,
      w: 8,
      h: 5,
    );
    final second = first.copyWith(x: 1);
    const secondUuid = 'second';
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardCanvas(
          key: canvas,
          tiles: [
            first,
            DashboardPanel(
              uuid: secondUuid,
              title: 'Second',
              type: second.type,
              x: second.x,
              y: second.y,
              w: second.w,
              h: second.h,
            ),
          ],
          language: 'en',
          editing: false,
          tileBuilder: (tile) => tile == first
              ? ListView.builder(
                  controller: scroll,
                  itemExtent: 30,
                  itemCount: 100,
                  itemBuilder: (_, index) => Text('$index'),
                )
              : const SizedBox.expand(),
          onPlacement: (_, _) {},
          onEdit: (_) {},
          onAdd: null,
        ),
      ),
    );
    final firstTile = find.byKey(const ValueKey('first'));
    final secondTile = find.byKey(const ValueKey(secondUuid));
    final viewport = tester.getRect(find.byType(DashboardCanvas));
    final initial = tester.getRect(firstTile);
    final extent = initial.expandToInclude(tester.getRect(secondTile));
    expect(extent.left, closeTo(viewport.left + 4, .1));
    expect(extent.right, closeTo(viewport.right - 4, .1));

    Future<void> wheel(double delta, {LogicalKeyboardKey? modifier}) async {
      if (modifier != null) await tester.sendKeyDownEvent(modifier);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: initial.center,
          scrollDelta: Offset(0, delta),
        ),
      );
      if (modifier != null) await tester.sendKeyUpEvent(modifier);
      await tester.pump();
    }

    await wheel(50);
    expect(scroll.offset, 50);
    expect(tester.getRect(firstTile), initial);
    final title = find.text('Log');
    final sample = find.text('4');
    final titleHeight = tester.getRect(title).height;
    final sampleHeight = tester.getRect(sample).height;
    await wheel(-65, modifier: LogicalKeyboardKey.controlLeft);
    final zoomed = tester.getRect(firstTile);
    expect(zoomed.width, greaterThan(initial.width));
    expect(zoomed.center.dx, closeTo(initial.center.dx, .01));
    expect(tester.getRect(title).height, greaterThan(titleHeight));
    expect(tester.getRect(sample).height, greaterThan(sampleHeight));
    await wheel(65, modifier: LogicalKeyboardKey.altLeft);
    expect(tester.getRect(firstTile).width, closeTo(initial.width, .01));
    expect(tester.getRect(title).height, closeTo(titleHeight, .01));
    await wheel(40, modifier: LogicalKeyboardKey.shiftLeft);
    final panned = tester.getRect(firstTile);
    expect(panned.left, closeTo(initial.left - 40, .01));
    expect(panned.top, closeTo(initial.top, .01));
    expect(scroll.offset, 50);
    canvas.currentState!.fitTiles();
    await tester.pump();
    expect(tester.getRect(firstTile), initial);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Alt wheel enlarges chart text after fitting a 4K viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(3840, 2160);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardCanvas(
          tiles: const [
            DashboardPanel(
              uuid: 'chart',
              title: 'History',
              type: 'timeseries',
              x: -4,
              y: -2,
              w: 8,
              h: 5,
            ),
          ],
          language: 'en',
          editing: false,
          tileBuilder: (_) => const Center(child: Text('1,234')),
          onPlacement: (_, _) {},
          onEdit: (_) {},
          onAdd: null,
        ),
      ),
    );
    final value = find.text('1,234');
    final fit = tester.getRect(value);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: fit.center,
        scrollDelta: const Offset(0, -120),
      ),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(tester.getRect(value).height, greaterThan(fit.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a user creates a tile from IO, then moves and resizes it', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 700);
    addTearDown(tester.view.reset);
    final api = _DashboardCanvasApi();
    final model = await _model(api, 'en');
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(width: 800, child: DashboardPage(uuid: 'board')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final addButton = find.widgetWithText(CatalogButton, 'Add a chart');
    expect(find.byType(WorkspaceSelect<int>), findsNWidgets(2));
    for (final timing in find.byType(WorkspaceSelect<int>).evaluate()) {
      expect(
        tester.getCenter(find.byWidget(timing.widget)).dy,
        closeTo(tester.getCenter(addButton).dy, .1),
      );
    }

    await tester.tap(addButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Greenhouse'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'temperature'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CatalogButton, 'Add'));
    await tester.pumpAndSettle();

    final first = api.board.tiles.single;
    expect(api.saved, hasLength(1));
    expect(first.type, 'stat');
    expect(first.sources.single.unitIoUuid, 'sensor');
    expect(first.sources.single.lastOnly, isTrue);
    final origin = tester.getCenter(find.byType(DashboardCanvas));
    final tile = tester.getCenter(find.byKey(ValueKey(first.uuid)).first);
    expect((tile.dx - origin.dx).abs(), lessThan(40));

    await tester.tap(find.widgetWithText(CatalogButton, 'Edit'));
    await tester.pumpAndSettle();
    final normalWidth = tester.getSize(find.byType(DashboardCanvas)).width;
    await tester.tap(find.byTooltip('Fullscreen'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(DashboardCanvas)).width,
      greaterThan(normalWidth),
    );
    expect(find.byTooltip('Exit fullscreen'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(DashboardCanvas)).width, normalWidth);
    expect(find.widgetWithText(CatalogButton, 'Done'), findsOneWidget);

    await tester.tap(find.byTooltip('Tile settings'));
    await tester.pumpAndSettle();
    final visualization = find.widgetWithText(TextButton, 'Large value');
    await tester.ensureVisible(visualization);
    await tester.tap(visualization);
    await tester.pumpAndSettle();
    final textType = find.widgetWithText(ListTile, 'Text');
    await tester.ensureVisible(textType);
    await tester.tap(textType);
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();
    final apply = find.widgetWithText(CatalogButton, 'Apply');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    final draftChart = tester.widget<PanelVisualization>(
      find.byType(PanelVisualization),
    );
    expect(draftChart.type, 'text');
    expect(draftChart.series.single.points.single.value, 31);
    expect(api.saved, hasLength(1));

    await tester.drag(
      find.byIcon(Icons.drag_indicator),
      const Offset(-130, -110),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byIcon(Icons.open_in_full), const Offset(130, 110));
    await tester.pumpAndSettle();
    expect(api.saved, hasLength(1));
    await tester.tap(find.widgetWithText(CatalogButton, 'Done'));
    await tester.pumpAndSettle();

    final changed = api.board.tiles.single;
    expect(api.saved, hasLength(2));
    expect(api.saved.last.revision, 1);
    expect(changed.uuid, first.uuid);
    expect(changed.type, 'text');
    expect(changed.x, lessThan(first.x));
    expect(changed.y, lessThan(first.y));
    expect(changed.w, greaterThan(first.w));
    expect(changed.h, greaterThan(first.h));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact Russian toolbar keeps time controls accessible', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 680);
    addTearDown(tester.view.reset);
    final model = await _model(_DashboardCanvasApi(), 'ru');
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: DashboardPage(uuid: 'board')),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> checkTimings(double width) async {
      if (width >= 690) {
        expect(find.byType(WorkspaceSelect<int>), findsNWidgets(2));
        return;
      }
      await tester.tap(find.byTooltip('Действия панели'));
      await tester.pumpAndSettle();
      final range = find.widgetWithText(SubmenuButton, 'Период');
      expect(range, findsOneWidget);
      expect(
        find.widgetWithText(SubmenuButton, 'Автообновление'),
        findsOneWidget,
      );
      await tester.tap(range);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItemButton, '5 мин'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(range, findsNothing);
    }

    for (final width in [320.0, 390.0, 690.0]) {
      tester.view.physicalSize = Size(width, 680);
      await tester.pumpAndSettle();
      await checkTimings(width);
      await tester.tap(find.byTooltip('Изменить'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Готово'), findsOneWidget);
      await checkTimings(width);
      expect(find.byTooltip('Готово'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('workspace-back')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Изменить'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}

Future<AppModel> _model(_DashboardCanvasApi api, String language) async {
  final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
  addTearDown(model.dispose);
  await model.load();
  model.vault.language = language;
  model.vault.instances.add(
    InstanceRecord(
      url: devInstanceUrl,
      token: 'token',
      userUuid: 'user',
      role: 'User',
      active: true,
      grafana: false,
    ),
  );
  return model;
}

class _DashboardCanvasApi extends PepeunitApi {
  _DashboardCanvasApi()
    : super(
        'https://unit.example',
        client: MockClient((_) async => http.Response('', 404)),
      );

  Dashboard board = const Dashboard(
    uuid: 'board',
    name: 'Greenhouse',
    refreshSeconds: 0,
  );
  final saved = <Dashboard>[];

  static const greenhouse = Unit(
    uuid: 'greenhouse',
    iconUuid: '',
    visibility: 'Private',
    name: 'Greenhouse',
    created: '',
    auto: false,
    branch: '',
    updated: '',
    creatorUuid: 'user',
    repoUuid: '',
  );

  @override
  Future<Dashboard> readDashboard(String token, String uuid) async => board;

  @override
  Future<Dashboard> saveDashboard(String token, Dashboard board) async {
    expect(token, 'token');
    saved.add(board);
    return this.board = board.copyWith(revision: board.revision + 1);
  }

  @override
  Future<Map<String, List<DashboardSeries>>> dashboardData(
    String token,
    String uuid, {
    DateTime? from,
    DateTime? to,
  }) async => _series(board.tiles, to!);

  @override
  Future<Map<String, List<DashboardSeries>>> previewDashboardData(
    String token,
    String uuid, {
    required List<DashboardPanel> tiles,
    required int timeRangeSeconds,
    DateTime? from,
    DateTime? to,
  }) async => _series(tiles, to!, preview: true);

  Map<String, List<DashboardSeries>> _series(
    List<DashboardPanel> tiles,
    DateTime to, {
    bool preview = false,
  }) => {
    for (final tile in tiles)
      tile.uuid: [
        DashboardSeries(
          unitIoUuid: 'sensor',
          name: 'greenhouse@temperature',
          points: [
            DashboardPoint(
              time: to,
              value: preview && tile.type == 'text' ? 31 : 21,
            ),
          ],
        ),
      ],
  };

  @override
  Future<({int count, List<Unit> units})> units({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'asc',
    String? creatorUuid,
    List<String>? visibility,
    bool? auto,
    String? repoUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) async => (count: 1, units: const [greenhouse]);

  @override
  Future<({int count, List<UnitIo> ios})> dashboardIos({
    required String token,
    required String unitUuid,
    required int offset,
    required int limit,
  }) => unitIos(token: token, offset: offset, limit: limit, unitUuid: unitUuid);

  @override
  Future<({int count, List<UnitIo> ios})> unitIos({
    required String token,
    required int offset,
    required int limit,
    String? unitUuid,
    String search = '',
    List<String>? types,
    String? outputUuid,
    String order = 'asc',
  }) async => (
    count: 1,
    ios: const [
      UnitIo(
        uuid: 'sensor',
        type: 'Output',
        visibility: 'Private',
        rewritable: false,
        topic: 'temperature',
        updated: '',
        pipeActive: true,
        created: '',
        unitUuid: 'greenhouse',
        creatorUuid: 'user',
        pipeYml: '{"processing_policy":{"policy_type":"LastValue"}}',
      ),
    ],
  );

  @override
  Future<UnitIoSchema?> readUnitIoSchema(String token, String uuid) async =>
      null;

  @override
  Future<Unit> readUnit(String token, String uuid) async => greenhouse;
}
