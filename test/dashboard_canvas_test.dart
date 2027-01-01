import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_canvas.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_note.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_page.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_chrome.dart';
import 'package:pepeunit_client/features/dashboards/dashboards_page.dart';
import 'package:pepeunit_client/features/dashboards/panel_visualization.dart';
import 'package:pepeunit_client/features/workspace/app_shell.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/hive/background.dart';
import 'package:pepeunit_client/hive/grain.dart';
import 'package:pepeunit_client/hive/hex_scene.dart';
import 'package:pepeunit_client/hive/scroll_behavior.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/units/unit.dart';

import 'support/local_account.dart';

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
      title: 'Chart',
      type: 'timeseries',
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
          tileBuilder: (tile) => DashboardTileContent(
            tile == first
                ? ListView.builder(
                    controller: scroll,
                    itemExtent: 30,
                    itemCount: 100,
                    itemBuilder: (_, index) => Text('$index'),
                  )
                : const SizedBox.expand(),
          ),
          onPlacement: (_, _) {},
          onEdit: (_) {},
        ),
      ),
    );
    final firstTile = find.byKey(const ValueKey('first'));
    final secondTile = find.byKey(const ValueKey(secondUuid));
    final viewport = tester.getRect(find.byType(DashboardCanvas));
    final initial = tester.getRect(firstTile);
    expect(WheelZoomRegion.hitTest(initial.center, tester.view.viewId), isTrue);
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
    final title = find.text('Chart');
    final sample = find.text('4');
    final titleHeight = tester.getRect(title).height;
    final sampleHeight = tester.getRect(sample).height;
    await wheel(-65, modifier: LogicalKeyboardKey.controlLeft);
    final zoomed = tester.getRect(firstTile);
    expect(zoomed.width, greaterThan(initial.width));
    expect(zoomed.center.dx, closeTo(initial.center.dx, .01));
    expect(tester.getRect(title).height, greaterThan(titleHeight));
    expect(tester.getRect(sample).height, greaterThan(sampleHeight));
    await wheel(65, modifier: LogicalKeyboardKey.controlLeft);
    expect(tester.getRect(firstTile).width, closeTo(initial.width, .01));
    expect(tester.getRect(title).height, closeTo(titleHeight, .01));
    await wheel(40, modifier: LogicalKeyboardKey.shiftLeft);
    final panned = tester.getRect(firstTile);
    expect(panned.left, closeTo(initial.left - 40, .01));
    expect(panned.top, closeTo(initial.top, .01));
    expect(scroll.offset, 50);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: panned.center,
        scrollDelta: const Offset(-40, 0),
      ),
    );
    await tester.pump();
    expect(tester.getRect(firstTile).left, closeTo(initial.left, .01));
    expect(tester.getRect(firstTile).top, closeTo(initial.top, .01));
    expect(scroll.offset, 50);
    canvas.currentState!.centerTiles();
    await tester.pump();
    final recentered = tester
        .getRect(firstTile)
        .expandToInclude(tester.getRect(secondTile));
    expect(recentered.center.dx, closeTo(viewport.center.dx, .01));
    expect(recentered.center.dy, closeTo(viewport.center.dy, .01));
    expect(tester.getRect(firstTile).width, closeTo(panned.width, .01));
    expect(canvas.currentState!.focusTile(secondUuid), isTrue);
    expect(canvas.currentState!.focusTile('missing'), isFalse);
    await tester.pump();
    expect(tester.getCenter(secondTile), viewport.center);
    canvas.currentState!.fitTiles();
    await tester.pump();
    expect(tester.getRect(firstTile), initial);
    expect(tester.takeException(), isNull);
  });

  for (final type in ['logs', 'text']) {
    testWidgets('$type wheel and scale signals stay in the tile', (
      tester,
    ) async {
      final tile = DashboardPanel(
        uuid: 'scrolling',
        title: 'History',
        type: type,
        x: -4,
        y: -2,
        w: 8,
        h: 5,
      );
      final time = DateTime.utc(2026, 12, 18);
      final points = type == 'logs'
          ? [
              for (var index = 0; index < 100; index++)
                DashboardPoint(
                  time: time.add(Duration(seconds: index)),
                  value: 'Entry $index',
                ),
            ]
          : [
              DashboardPoint(
                time: time,
                value: {
                  for (var index = 0; index < 100; index++) 'key$index': index,
                },
              ),
            ];
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardCanvas(
            tiles: [tile],
            language: 'en',
            editing: false,
            tileBuilder: (_) => DashboardTileContent(
              PanelVisualization(
                type: type,
                series: [
                  DashboardSeries(unitIoUuid: 'io', name: 'IO', points: points),
                ],
                language: 'en',
                showTime: false,
              ),
            ),
            onPlacement: (_, _) {},
            onEdit: (_) {},
          ),
        ),
      );
      final card = find.byKey(const ValueKey('scrolling'));
      final initial = tester.getRect(card);
      final scrollable = find.byType(Scrollable);
      final scroll = tester.state<ScrollableState>(scrollable).position;
      final forward = scroll.axisDirection == AxisDirection.up ? -60.0 : 60.0;
      expect(scroll.maxScrollExtent, greaterThan(0));

      Future<void> wheel(
        Offset delta, {
        Offset? at,
        LogicalKeyboardKey? modifier,
      }) async {
        if (modifier != null) await tester.sendKeyDownEvent(modifier);
        await tester.sendEventToBinding(
          PointerScrollEvent(
            kind: PointerDeviceKind.mouse,
            position: at ?? tester.getCenter(scrollable),
            scrollDelta: delta,
          ),
        );
        if (modifier != null) await tester.sendKeyUpEvent(modifier);
        await tester.pump();
      }

      await wheel(Offset(0, forward));
      expect(scroll.pixels, greaterThan(0));
      expect(tester.getRect(card), initial);
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pump();
      await wheel(Offset(0, forward));
      expect(scroll.pixels, scroll.maxScrollExtent);
      expect(tester.getRect(card), initial);
      scroll.jumpTo(0);
      await tester.pump();
      await wheel(Offset(0, -forward));
      await wheel(const Offset(60, 0));
      await wheel(const Offset(0, 60), modifier: LogicalKeyboardKey.shiftLeft);
      expect(scroll.pixels, 0);
      expect(tester.getRect(card), initial);

      await wheel(
        const Offset(0, -60),
        modifier: LogicalKeyboardKey.controlLeft,
      );
      await tester.sendEventToBinding(
        PointerScaleEvent(
          kind: PointerDeviceKind.trackpad,
          position: tester.getCenter(scrollable),
          scale: 1.5,
        ),
      );
      await tester.pump();
      expect(tester.getRect(card), initial);

      final background =
          tester.getTopLeft(find.byType(DashboardCanvas)) + const Offset(1, 1);
      await wheel(const Offset(20, 10), at: background);
      expect(tester.getRect(card), initial.shift(const Offset(-20, -10)));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Alt and Control wheel enlarge charts after fitting a 4K viewport',
    (tester) async {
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
            tileBuilder: (_) =>
                const DashboardTileContent(Center(child: Text('1,234'))),
            onPlacement: (_, _) {},
            onEdit: (_) {},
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
      final altZoomed = tester.getRect(value);
      expect(altZoomed.height, greaterThan(fit.height));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: tester.getRect(value).center,
          scrollDelta: const Offset(0, -120),
        ),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      final zoomed = tester.getRect(value);
      expect(zoomed.height, greaterThan(altZoomed.height));
      await tester.sendEventToBinding(
        PointerScaleEvent(
          kind: PointerDeviceKind.mouse,
          position: zoomed.center,
          scale: 1.25,
        ),
      );
      await tester.pump();
      expect(tester.getRect(value).height, greaterThan(zoomed.height));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pan and continuous zoom reuse chart layouts until zoom settles',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(2000, 1400);
      addTearDown(tester.view.reset);
      final layouts = <String, int>{};
      final tiles = [
        for (var row = 0; row < 4; row++)
          for (var column = 0; column < 5; column++)
            DashboardPanel(
              uuid: '$row-$column',
              title: 'History',
              type: 'timeseries',
              x: column * 8,
              y: row * 5,
              w: 8,
              h: 5,
            ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardCanvas(
            tiles: tiles,
            language: 'en',
            editing: false,
            tileBuilder: (tile) => DashboardTileContent(
              LayoutBuilder(
                builder: (_, _) {
                  layouts.update(
                    tile.uuid,
                    (count) => count + 1,
                    ifAbsent: () => 1,
                  );
                  return const SizedBox.expand();
                },
              ),
            ),
            onPlacement: (_, _) {},
            onEdit: (_) {},
          ),
        ),
      );
      final initial = Map.of(layouts);
      expect(initial, hasLength(tiles.length));
      final tile = find.byKey(const ValueKey('1-2'));
      final fitted = tester.getRect(tile);
      final title = find.descendant(of: tile, matching: find.text('History'));
      final fittedTitleHeight = tester.getRect(title).height;

      Future<void> wheel(double delta, LogicalKeyboardKey modifier) async {
        await tester.sendKeyDownEvent(modifier);
        await tester.sendEventToBinding(
          PointerScrollEvent(
            kind: PointerDeviceKind.mouse,
            position: fitted.center,
            scrollDelta: Offset(0, delta),
          ),
        );
        await tester.sendKeyUpEvent(modifier);
        await tester.pump(const Duration(milliseconds: 16));
      }

      await wheel(15, LogicalKeyboardKey.shiftLeft);
      expect(tester.getRect(tile).left, closeTo(fitted.left - 15, .01));
      expect(layouts, initial);
      for (var tick = 0; tick < 6; tick++) {
        await wheel(-10, LogicalKeyboardKey.controlLeft);
        expect(layouts, initial);
      }
      final zoomed = tester.getRect(tile);
      expect(zoomed.width, greaterThan(fitted.width));

      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getRect(tile), zoomed);
      expect(layouts['1-2'], initial['1-2']! + 1);
      expect(
        tester.getRect(title).height / fittedTitleHeight,
        lessThan(zoomed.width / fitted.width),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('large zoom bounds chart layout and evicts offscreen cards', (
    tester,
  ) async {
    const viewport = Size(1600, 900);
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = viewport * 2;
    addTearDown(tester.view.reset);
    final canvas = GlobalKey<DashboardCanvasState>();
    const tile = DashboardPanel(
      uuid: 'large',
      title: 'History',
      type: 'timeseries',
      x: -12,
      y: -12,
      w: 24,
      h: 24,
    );
    var builds = 0;
    var layout = Size.zero;
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardCanvas(
          key: canvas,
          tiles: const [tile],
          language: 'en',
          editing: false,
          tileBuilder: (_) {
            builds++;
            return DashboardTileContent(
              LayoutBuilder(
                builder: (_, constraints) {
                  layout = constraints.biggest;
                  return const SizedBox.expand();
                },
              ),
            );
          },
          onPlacement: (_, _) {},
          onEdit: (_) {},
        ),
      ),
    );
    final card = find.byKey(const ValueKey('large'));
    final fittedSize = tester.getSize(card);
    final center = tester.getCenter(card);
    for (var steps = 0; steps < 18; steps++) {
      canvas.currentState!.zoomIn();
    }
    await tester.pump();
    expect(tester.getSize(card).width, greaterThan(fittedSize.width * 4));
    expect(tester.getCenter(card), center);
    expect(layout.width, lessThanOrEqualTo(viewport.width));
    expect(layout.height, lessThanOrEqualTo(viewport.height));
    expect(builds, 1);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: center,
        scrollDelta: const Offset(0, 20000),
      ),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(card, findsNothing);
    expect(builds, 1);

    canvas.currentState!.centerTiles();
    await tester.pump();
    expect(card, findsOneWidget);
    expect(builds, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edit gestures move the whole tile and resize from any edge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const tile = DashboardPanel(
      uuid: 'first',
      title: 'History',
      type: 'timeseries',
      x: -4,
      y: -2,
      w: 8,
      h: 5,
    );
    final placements = <DashboardTileGeometry>[];
    var settings = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardCanvas(
          tiles: const [tile],
          language: 'en',
          editing: true,
          tileBuilder: (_) => const DashboardTileContent(SizedBox.expand()),
          onPlacement: (id, geometry) {
            expect(id, tile.uuid);
            placements.add(geometry);
          },
          onEdit: (_) => settings++,
        ),
      ),
    );
    final frame = find.byKey(ValueKey(tile.uuid));
    final rect = tester.getRect(frame);
    final step = rect.width * 48 / (tile.w * 48 - 8);

    Future<void> drag(
      Offset position,
      Offset offset, {
      PointerDeviceKind kind = PointerDeviceKind.mouse,
    }) async {
      await tester.dragFrom(position, offset, kind: kind);
      await tester.pump();
    }

    await tester.tap(find.byTooltip('Tile settings'));
    expect(settings, 1);
    expect(placements, isEmpty);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    expect(find.byIcon(Icons.open_in_full), findsNothing);

    await drag(rect.center, Offset(step, step));
    await drag(rect.centerLeft + const Offset(4, 0), Offset(-step, step));
    await drag(rect.centerRight - const Offset(4, 0), Offset(step, step));
    await drag(rect.topCenter + const Offset(0, 4), Offset(step, -step));
    await drag(rect.bottomCenter - const Offset(0, 4), Offset(step, step));
    await drag(rect.topLeft + const Offset(4, 4), Offset(-step, -step));
    await drag(
      rect.bottomRight - const Offset(4, 4),
      Offset(step, step),
      kind: PointerDeviceKind.touch,
    );
    expect(placements, [
      (x: -3, y: -1, w: 8, h: 5),
      (x: -5, y: -2, w: 9, h: 5),
      (x: -4, y: -2, w: 9, h: 5),
      (x: -4, y: -3, w: 8, h: 6),
      (x: -4, y: -2, w: 8, h: 6),
      (x: -5, y: -3, w: 9, h: 6),
      (x: -4, y: -2, w: 9, h: 6),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short tiles give one value most of the available space', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(480, 720);
    addTearDown(tester.view.reset);
    final font = FontLoader('OpenGost Type B')
      ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
    await font.load();
    const tile = DashboardPanel(
      uuid: 'stat',
      title: 'Temperature',
      type: 'stat',
      x: -2,
      y: -2,
      w: 4,
      h: 3,
      sources: [DashboardSource(unitIoUuid: 'sensor')],
    );
    final api = _DashboardCanvasApi(truncated: true);
    api.board = api.board.copyWith(tiles: [tile]);
    final model = await _model(api, 'en');
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'OpenGost Type B'),
          home: const DashboardPage(uuid: 'board'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final notice = find.byTooltip(
      'Some samples are shown. Shorten the range for more detail.',
    );
    final title = find.text(tile.title);
    expect(tester.getCenter(notice).dy, closeTo(tester.getCenter(title).dy, 1));

    final frame = find.byKey(ValueKey(tile.uuid)).first;
    final cell = tester.getSize(frame).width / tile.w;
    Future<void> layoutAction(String label) async {
      await tester.tap(find.byTooltip('Dashboard settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, label));
      await tester.pumpAndSettle();
    }

    await layoutAction('Edit');
    await tester.dragFrom(
      tester.getRect(frame).bottomCenter - const Offset(0, 4),
      Offset(0, -cell),
    );
    await tester.pumpAndSettle();
    await layoutAction('Done');
    expect(api.board.tiles.single.h, 2);
    final value = tester.getRect(find.text('21'));
    expect(value.width, greaterThan(tester.getSize(frame).height * .54));

    await layoutAction('Edit');
    await tester.dragFrom(
      tester.getRect(frame).centerRight - const Offset(4, 0),
      Offset(-cell * 3, 0),
    );
    await tester.pumpAndSettle();
    await layoutAction('Done');
    expect(api.board.tiles.single.w, 2);
    expect(find.text('21'), findsOneWidget);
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
    final router = GoRouter(
      initialLocation: '/dashboards/board',
      routes: [
        GoRoute(
          path: '/dashboards/board',
          builder: (_, _) => const DashboardPage(uuid: 'board'),
        ),
        GoRoute(
          path: '/dashboards/search',
          builder: (_, _) => const Text('Dashboard list'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: GrainBox(
              tile: sceneGrain,
              child: WorkspaceShell(
                router: router,
                background: true,
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mosaic = find.byType(HiveBackground);
    final background = tester.element(mosaic);
    final grain = find.byWidgetPredicate(
      (widget) => widget is GrainBox && widget.tile == sceneGrain,
    );
    final paper = tester.element(grain);
    final title = tester.widget<Text>(find.text('Greenhouse'));
    expect(title.style?.fontSize, 32);
    final shellNavigation = find.byKey(const ValueKey('shell-version'));
    expect(shellNavigation, findsOneWidget);
    final addButton = find.byWidgetPredicate(
      (widget) => widget is CatalogButton && widget.hint == 'add-tile',
    );
    expect(addButton, findsOneWidget);
    expect(
      tester.getCenter(find.byType(DashboardTimingControls)).dy,
      greaterThan(tester.getCenter(addButton).dy),
    );

    await tester.tap(addButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Chart'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Greenhouse'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'temperature'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(CatalogButton, 'Add'),
      ),
    );
    await tester.pumpAndSettle();

    final first = api.board.tiles.single;
    expect(api.saved, hasLength(1));
    expect(first.type, 'stat');
    expect(first.showSource, isFalse);
    expect(first.showTime, isTrue);
    expect(first.sources.single.unitIoUuid, 'sensor');
    expect(first.sources.single.lastOnly, isTrue);
    final origin = tester.getCenter(find.byType(DashboardCanvas));
    final tile = tester.getCenter(find.byKey(ValueKey(first.uuid)).first);
    expect((tile.dx - origin.dx).abs(), lessThan(40));

    await tester.tap(find.widgetWithText(CatalogButton, 'Edit'));
    await tester.pumpAndSettle();
    expect(addButton, findsOneWidget);
    expect(
      tester
          .widget<CatalogButton>(
            find.widgetWithIcon(CatalogButton, Icons.close),
          )
          .danger,
      isTrue,
    );
    final normalWidth = tester.getSize(find.byType(DashboardCanvas)).width;
    final viewport = tester.getRect(find.byType(DashboardCanvas));
    expect(tester.getRect(find.byTooltip('Zoom in')).bottom, viewport.bottom);
    expect(700 - viewport.bottom, 1100 - viewport.right);
    await tester.tap(find.byTooltip('Fullscreen'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(DashboardCanvas)).width,
      greaterThan(normalWidth),
    );
    expect(find.byTooltip('Exit fullscreen'), findsOneWidget);
    expect(shellNavigation, findsNothing);
    expect(tester.element(mosaic), same(background));
    expect(tester.element(grain), same(paper));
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

    final frame = find.byKey(ValueKey(first.uuid)).first;
    await tester.dragFrom(tester.getCenter(frame), const Offset(-130, -110));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      tester.getRect(frame).bottomRight - const Offset(4, 4),
      const Offset(130, 110),
    );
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

    await tester.tap(find.byTooltip('Fullscreen'));
    await tester.pumpAndSettle();
    router.go('/dashboards/search');
    await tester.pumpAndSettle();
    expect(find.text('Dashboard list'), findsOneWidget);
    expect(shellNavigation, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a text block can be created and edited without fetching data', (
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
        child: const MaterialApp(home: DashboardPage(uuid: 'board')),
      ),
    );
    await tester.pumpAndSettle();

    final add = find.byWidgetPredicate(
      (widget) => widget is CatalogButton && widget.hint == 'add-tile',
    );
    expect(add, findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();
    for (final label in ['Chart', 'Controls', 'Link', 'Text block']) {
      expect(find.widgetWithText(MenuItemButton, label), findsOneWidget);
    }
    await tester.tap(find.widgetWithText(MenuItemButton, 'Text block'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardNoteEditor), findsOneWidget);

    Finder field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );
    final apply = find.widgetWithText(CatalogButton, 'Apply');
    const initial = 'Check the pump.\nVent at noon.';
    await tester.enterText(field('Text'), initial);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.byType(DashboardNoteTile), findsOneWidget);
    expect(find.text(initial), findsOneWidget);
    final note = api.board.tiles.single;
    expect(note.type, 'note');
    expect(note.title, 'Text block');
    expect(note.note, initial);
    expect(note.sources, isEmpty);
    expect(api.saved, hasLength(1));

    await tester.tap(find.widgetWithText(CatalogButton, 'Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tile settings'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field('Text')).controller!.text, initial);
    await tester.enterText(field('Tile title'), 'Maintenance');
    const updated = 'Vent closed.';
    await tester.enterText(field('Text'), updated);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.text(updated), findsOneWidget);
    expect(api.saved, hasLength(1));
    await tester.tap(find.widgetWithText(CatalogButton, 'Done'));
    await tester.pumpAndSettle();

    expect(api.saved, hasLength(2));
    final saved = api.board.tiles.single;
    expect(saved.uuid, note.uuid);
    expect(saved.title, 'Maintenance');
    expect(saved.note, updated);
    expect(find.text(updated), findsOneWidget);
    expect(find.byType(PanelVisualization), findsNothing);
    expect(api.dataReads, 0);
    expect(api.previewReads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'existing dashboard commands are visible on every client',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.reset);
      final api = _DashboardCanvasApi();
      api.board = api.board.copyWith(
        tiles: const [
          DashboardPanel(
            uuid: 'command',
            title: 'Device control',
            type: 'controls',
            x: -3,
            y: -2,
            w: 6,
            h: 4,
            control: DashboardControl(
              unitIoUuid: 'input',
              mode: 'buttons',
              buttons: [DashboardControlButton(label: 'Run', payload: '1')],
            ),
          ),
        ],
      );
      final model = await _model(api, 'en');
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: DashboardPage(uuid: 'board')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Device control'), findsOneWidget);
      final add = find.widgetWithText(CatalogButton, 'Add');
      expect(tester.widget<CatalogButton>(add).primary, isTrue);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItemButton, 'Chart'), findsOneWidget);
      expect(find.widgetWithText(MenuItemButton, 'Controls'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(CatalogButton, 'Edit'));
      await tester.pumpAndSettle();
      expect(tester.widget<CatalogButton>(add).primary, isFalse);
      final done = find.widgetWithText(CatalogButton, 'Done');
      expect(tester.widget<CatalogButton>(done).primary, isTrue);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.linux,
    }),
  );

  testWidgets('a phone keeps dashboard title and timing on one line', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 680);
    addTearDown(tester.view.reset);
    final api = _DashboardCanvasApi();
    api.board = api.board.copyWith(name: 'Dashboard with a long title');
    final model = await _model(api, 'ru');
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: DashboardPage(uuid: 'board')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('6 ч'), findsOneWidget);

    Future<void> checkTimings(double width) async {
      final range = find.byTooltip('Период');
      final refresh = find.byTooltip('Обновить');
      final interval = find.byTooltip('Интервал обновления');
      expect(
        find.text('Обновить'),
        width < 560 ? findsNothing : findsOneWidget,
      );
      expect(tester.getCenter(refresh).dy, tester.getCenter(range).dy);
      expect(tester.getCenter(interval).dy, tester.getCenter(range).dy);
      if (width < 560) {
        expect(tester.getSize(refresh).width, 44);
        expect(tester.getSize(range).width, greaterThanOrEqualTo(44));
        expect(tester.getSize(interval).width, greaterThanOrEqualTo(44));
      }
      if (width >= 320 && width < 560) {
        final title = find.text(api.board.name);
        expect(tester.getCenter(refresh).dy, tester.getCenter(title).dy);
        expect(
          tester.getCenter(find.byTooltip('Настройки дашборда')).dy,
          tester.getCenter(title).dy,
        );
        expect(
          tester.getCenter(find.byTooltip('Назад')).dy,
          tester.getCenter(title).dy,
        );
      }
      expect(find.text('Выкл.'), findsOneWidget);
      await tester.tap(range);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItemButton, '5 мин'), findsOneWidget);
      expect(find.widgetWithText(MenuItemButton, '20 мин'), findsOneWidget);
      expect(find.widgetWithText(MenuItemButton, '1 мин'), findsNothing);
      expect(find.widgetWithText(MenuItemButton, '15 мин'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItemButton, '20 мин'), findsNothing);

      await tester.tap(interval);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItemButton, '30 с'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItemButton, '30 с'), findsNothing);
    }

    Future<void> layoutAction(double width, String label) async {
      if (width < 560) {
        await tester.tap(find.byTooltip('Настройки дашборда'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(MenuItemButton, label));
      } else {
        await tester.tap(find.byTooltip(label));
      }
      await tester.pumpAndSettle();
    }

    final canvas = find.byType(DashboardCanvas);
    for (final width in [280.0, 320.0, 390.0, 690.0]) {
      tester.view.physicalSize = Size(width, 680);
      await tester.pumpAndSettle();
      await checkTimings(width);
      await layoutAction(width, 'Изменить');
      expect(tester.widget<DashboardCanvas>(canvas).editing, isTrue);
      await checkTimings(width);
      await layoutAction(width, 'Отмена');
      expect(tester.widget<DashboardCanvas>(canvas).editing, isFalse);
      expect(tester.takeException(), isNull);
    }

    tester.view.physicalSize = const Size(320, 680);
    final dispatcher = tester.platformDispatcher;
    dispatcher.textScaleFactorTestValue = 2;
    addTearDown(dispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.byTooltip('Обновить')).dy,
      greaterThan(tester.getCenter(find.text(api.board.name)).dy),
    );
    expect(tester.takeException(), isNull);
    dispatcher.clearTextScaleFactorTestValue();
    tester.view.physicalSize = const Size(690, 680);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Период'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, '20 мин'));
    await tester.pumpAndSettle();
    expect(find.text('Период · 20 мин'), findsOneWidget);
    expect(api.board.timeRangeSeconds, 1200);

    await tester.tap(find.byTooltip('Интервал обновления'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, '30 с'));
    await tester.pumpAndSettle();
    expect(find.text('30 с'), findsOneWidget);
    expect(api.board.refreshSeconds, 30);

    final reads = api.reads;
    await tester.tap(find.byTooltip('Обновить'));
    await tester.pumpAndSettle();
    expect(api.reads, reads + 1);
  });

  testWidgets(
    'rename saves the open dashboard once and keeps refresh running',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 710);
      addTearDown(tester.view.reset);
      final api = _DashboardCanvasApi()..board = _renameBoard;
      final model = await _model(api, 'en');
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: DashboardPage(uuid: 'board')),
        ),
      );
      await tester.pumpAndSettle();
      final settings = find.byTooltip('Dashboard settings');
      final rename = find.widgetWithText(MenuItemButton, 'Rename');
      final name = find.byKey(const ValueKey('dashboard-rename-name'));
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.tap(settings);
      await tester.pumpAndSettle();
      await tester.tap(rename);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(name).controller!.text,
        _renameBoard.name,
      );
      for (final invalid in [' Greenhouse ', '  ', 'a\tb', 'a' * 121]) {
        await tester.enterText(name, invalid);
        await tester.pump();
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
      }

      api.saveFailure = ApiException(409, '{"error_code":287112}');
      await tester.enterText(name, 'Warehouse');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        find.text('A dashboard with that name already exists.'),
        findsOneWidget,
      );
      expect(api.board, same(_renameBoard));
      expect(tester.widget<TextField>(name).controller!.text, 'Warehouse');
      api.saveFailure = ApiException(400, '{"error_code":287113}');
      await tester.enterText(name, 'Second name');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        find.text('This dashboard has changed. Refresh it before saving.'),
        findsOneWidget,
      );
      expect(api.board, same(_renameBoard));
      api.saveFailure = null;
      await tester.enterText(name, '  East wing  ');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(name, findsNothing);
      expect(find.text('East wing'), findsOneWidget);
      expect(api.saved.single.uuid, _renameBoard.uuid);
      expect(api.saved.single.toJson(), {
        ..._renameBoard.toJson(),
        'name': 'East wing',
      });
      expect(api.reads, 1);
      expect(api.board.revision, _renameBoard.revision + 1);
      final reads = api.dataReads;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(api.dataReads, greaterThan(reads));
      await tester.tap(settings);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Edit'));
      await tester.pumpAndSettle();
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(rename, findsNothing);
      await tester.tap(find.widgetWithText(MenuItemButton, 'Done'));
      await tester.pumpAndSettle();
      expect(api.saved.last.name, 'East wing');
      expect(api.saved.last.revision, _renameBoard.revision + 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'rename from a preview reads the complete board and checks the session',
    (tester) async {
      final api = _DashboardCanvasApi()..board = _renameBoard;
      final model = await _model(api, 'ru');
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: DashboardsPage(scope: 5)),
        ),
      );
      await tester.pumpAndSettle();
      final rename = find.descendant(
        of: find.byKey(const ValueKey('dashboard:board')),
        matching: find.byTooltip('Переименовать'),
      );
      final name = find.byKey(const ValueKey('dashboard-rename-name'));
      final save = find.widgetWithText(FilledButton, 'Сохранить');
      await tester.tap(rename);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(name, findsNothing);
      expect(api.reads, 0);
      await tester.tap(rename);
      await tester.pumpAndSettle();
      await tester.enterText(name, 'Север');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(api.reads, 1);
      expect(api.saved.single.toJson(), {
        ..._renameBoard.toJson(),
        'name': 'Север',
      });
      expect(find.text('Север'), findsOneWidget);
      expect(model.dashboardTotal, 2);

      await tester.tap(rename);
      await tester.pumpAndSettle();
      await tester.enterText(name, 'Юг');
      await tester.pump();
      api.onRead = () => model.target!.token = 'changed';
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        find.text('Активный инстанс или сеанс изменился.'),
        findsOneWidget,
      );
      expect(api.saved, hasLength(1));
      expect(api.board.name, 'Север');
    },
  );

  testWidgets('confirming deletion refreshes the existing dashboard list', (
    tester,
  ) async {
    final api = _DashboardCanvasApi();
    final model = await _model(api, 'en');
    final router = GoRouter(
      initialLocation: '/dashboards/search',
      routes: [
        GoRoute(
          path: '/dashboards/search',
          builder: (_, _) => const DashboardsPage(scope: 5),
        ),
        GoRoute(
          path: '/dashboards/:uuid',
          builder: (_, state) =>
              DashboardPage(uuid: state.pathParameters['uuid']!),
          routes: [
            GoRoute(
              path: 'delete',
              builder: (_, state) =>
                  DashboardDeletePage(uuid: state.pathParameters['uuid']!),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    final boardCard = find.byKey(const ValueKey('dashboard:board'));
    expect(boardCard, findsOneWidget);
    await tester.tap(boardCard);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Dashboard settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Delete dashboard'));
    await tester.pumpAndSettle();
    expect(api.deleted, isEmpty);
    await tester.tap(find.widgetWithText(CatalogButton, 'Delete dashboard'));
    await tester.pumpAndSettle();
    expect(api.deleted, ['board']);
    expect(find.byType(DashboardsPage), findsOneWidget);
    expect(boardCard, findsNothing);
    expect(find.byKey(const ValueKey('dashboard:other')), findsOneWidget);
  });
}

const _renameBoard = Dashboard(
  uuid: 'board',
  name: 'Greenhouse',
  revision: 12,
  timeRangeSeconds: 7200,
  refreshSeconds: 10,
  tiles: [
    DashboardPanel(
      uuid: 'temperature',
      title: 'Temperature',
      type: 'stat',
      x: -3,
      y: -2,
      w: 6,
      h: 4,
      sources: [DashboardSource(unitIoUuid: 'sensor', lastOnly: true)],
    ),
  ],
);

Future<AppModel> _model(_DashboardCanvasApi api, String language) async {
  final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
  addTearDown(model.dispose);
  await model.load();
  useLocalAccount(model.vault);
  model.vault.language = language;
  model.vault.instances.add(
    InstanceRecord(
      url: devInstanceUrl,
      token: 'token',
      userUuid: 'user',
      role: 'User',
      active: true,
    ),
  );
  return model;
}

class _DashboardCanvasApi extends PepeunitApi {
  _DashboardCanvasApi({this.truncated = false})
    : super(
        'https://unit.example',
        client: MockClient((_) async => http.Response('', 404)),
      );

  final bool truncated;
  Dashboard board = const Dashboard(
    uuid: 'board',
    name: 'Greenhouse',
    refreshSeconds: 0,
  );
  final saved = <Dashboard>[];
  ApiException? saveFailure;
  VoidCallback? onRead;
  final deleted = <String>[];
  var reads = 0;
  var dataReads = 0;
  var previewReads = 0;

  @override
  Future<({int count, List<Dashboard> dashboards})> dashboards({
    required String token,
    required int offset,
    required int limit,
    String search = '',
    String order = 'desc',
  }) async {
    final dashboards = [
      if (!deleted.contains(board.uuid)) board.copyWith(tiles: const []),
      const Dashboard(uuid: 'other', name: 'Warehouse'),
    ];
    return (count: dashboards.length, dashboards: dashboards);
  }

  @override
  Future<void> deleteDashboard(String token, String uuid) async {
    expect(token, 'token');
    deleted.add(uuid);
  }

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
  Future<Dashboard> readDashboard(String token, String uuid) async {
    reads++;
    onRead?.call();
    return board;
  }

  @override
  Future<Dashboard> saveDashboard(String token, Dashboard board) async {
    expect(token, 'token');
    if (saveFailure case final failure?) throw failure;
    saved.add(board);
    return this.board = board.copyWith(revision: board.revision + 1);
  }

  @override
  Future<Map<String, List<DashboardSeries>>> dashboardData(
    String token,
    String uuid, {
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) async {
    dataReads++;
    return _series(board.tiles, to!);
  }

  @override
  Future<Map<String, List<DashboardSeries>>> previewDashboardData(
    String token,
    String uuid, {
    required List<DashboardPanel> tiles,
    required int timeRangeSeconds,
    DateTime? from,
    DateTime? to,
    Map<String, List<DashboardSeries>> previous = const {},
  }) async {
    previewReads++;
    return _series(tiles, to!, preview: true);
  }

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
          truncated: truncated,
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
    String? status,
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
    String search = '',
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
