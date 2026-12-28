import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_units.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_link.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_note.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_tile_editor.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_unit_picker.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_visualization_picker.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_switch.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(DashboardUnits.load);

  testWidgets(
    'each selected I/O opens its DataPipe and returns to the tile draft',
    (tester) async {
      final model = _PipeEditorModel();
      final router = await _openPipeEditor(tester, model);
      final title = find.widgetWithText(TextField, 'Tile title');
      await tester.enterText(title, 'Unsaved name');
      await tester.tap(find.widgetWithText(ListTile, 'Greenhouse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('temperature')));
      await tester.pumpAndSettle();
      await _selectEditorTab(tester, 'selected');
      final latest = find
          .widgetWithText(CheckboxListTile, 'Last value only')
          .first;
      await tester.tap(latest);
      await tester.pumpAndSettle();
      expect(model.reads, isEmpty);
      for (final (uuid, unit) in [
        ('temperature', 'greenhouse'),
        ('saved', 'garage'),
      ]) {
        final pipe = find.byKey(ValueKey('dashboard-source-pipe:$uuid'));
        await tester.ensureVisible(pipe);
        await tester.tap(pipe);
        await tester.pumpAndSettle();
        expect(find.text('/units/$unit/io/$uuid?view=pipe'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(title).controller!.text,
          'Unsaved name',
        );
        expect(tester.widget<CheckboxListTile>(latest).value, isTrue);
        expect(find.byTooltip('Remove source'), findsNWidgets(2));
      }
      expect(model.reads, ['saved']);
    },
  );

  testWidgets('an unavailable or shared DataPipe cannot be opened', (
    tester,
  ) async {
    final model = _PipeEditorModel();
    final router = await _openPipeEditor(tester, model, width: 340);
    await _selectEditorTab(tester, 'selected');
    final pipe = find.byKey(const ValueKey('dashboard-source-pipe:saved'));
    expect(tester.widget<CatalogButton>(pipe).iconOnly, isTrue);
    model.resolve = (id) async => _io('garage', id, creator: 'another-owner');
    await tester.tap(pipe);
    await tester.pumpAndSettle();
    expect(find.textContaining('Only the topic owner'), findsOneWidget);
    expect(router.state.uri.path, '/');
    model.portraits[devInstanceUrl] = const InstancePortrait(
      url: devInstanceUrl,
      datapipe: false,
    );
    await _selectEditorTab(tester, 'settings');
    await _selectEditorTab(tester, 'selected');
    expect(pipe, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching sessions cancels a pending source lookup', (
    tester,
  ) async {
    final pending = Completer<UnitIo>();
    final model = _PipeEditorModel()..resolve = (_) => pending.future;
    final router = await _openPipeEditor(tester, model);
    await _selectEditorTab(tester, 'selected');
    final pipe = find.byKey(const ValueKey('dashboard-source-pipe:saved'));
    await tester.tap(pipe);
    await tester.pump();
    expect(tester.widget<CatalogButton>(pipe).onPressed, isNull);
    model.target!.token = 'another-session';
    pending.complete(_io('garage', 'saved'));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/');
    expect(find.byType(DashboardTileEditor), findsOneWidget);
    expect(pipe, findsNothing);
  });

  testWidgets('cancel and remove remain distinct in both short tile editors', (
    tester,
  ) async {
    const tile = DashboardPanel(
      uuid: 'tile',
      title: 'Title',
      type: 'note',
      note: 'Body',
      x: 0,
      y: 0,
      w: 6,
      h: 4,
    );
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = tester.element(find.byType(Scaffold));
    for (final editor in [
      DashboardNoteEditor(language: 'en', position: tile.geometry, panel: tile),
      DashboardLinkEditor(
        language: 'en',
        position: tile.geometry,
        panel: tile.copyWith(
          type: 'link',
          link: const DashboardLink(url: '/units/search'),
        ),
      ),
    ]) {
      Future<DashboardTileEdit?> choose(String label) async {
        final result = showDialog<DashboardTileEdit>(
          context: context,
          builder: (_) => editor,
        );
        await tester.pumpAndSettle();
        final button = find.widgetWithText(CatalogButton, label);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        return result;
      }

      expect(await choose('Cancel'), isNull);
      expect(await choose('Remove'), (tile: null, remove: true));
    }
  });

  testWidgets('a website link can be saved on a narrow editor', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    DashboardTileEdit? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          inputDecorationTheme: const InputDecorationTheme(
            isCollapsed: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await showDialog<DashboardTileEdit>(
                  context: context,
                  builder: (_) => const DashboardLinkEditor(
                    language: 'en',
                    position: (x: 0, y: 0, w: 6, h: 4),
                  ),
                );
              },
              child: const Text('Open editor'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    final website = find.widgetWithText(TextField, 'Website address');
    final apply = find.widgetWithText(CatalogButton, 'Apply');
    expect(tester.widget<TextField>(website).decoration?.isCollapsed, isFalse);

    await tester.enterText(website, '/dashboards/search');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(
      find.text('Enter an address that starts with https:// or http://.'),
      findsOneWidget,
    );

    await tester.enterText(website, ' HTTPS://Google.com ');
    await tester.ensureVisible(find.text('Website'));
    await tester.tap(find.text('Website'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pepeunit page'));
    await tester.pumpAndSettle();
    expect(website, findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'Path in Pepeunit'),
      '/dashboards/search',
    );
    await tester.tap(find.text('Pepeunit page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Website'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(website).controller?.text,
      ' HTTPS://Google.com ',
    );

    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(saved?.tile?.link?.url, 'https://google.com');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a link tile only looks up the favicon of a website', (
    tester,
  ) async {
    Uri? opened;
    Future<void> show(String url) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              height: 60,
              child: DashboardLinkTile(
                link: DashboardLink(url: url),
                language: 'en',
                open: (uri) => opened = uri,
              ),
            ),
          ),
        ),
      ),
    );
    const url = 'https://google.com:444/search?q=value#result';
    await show(url);
    final size = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect(
      (size.imageProvider as NetworkImage).url,
      'https://google.com:444/favicon.ico',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('google.com'));
    expect(opened, Uri.parse(url));

    await show('/dashboards/search');
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.link), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'devices load lazily and numeric arrays preview without overrides',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = _EditorModel(paginatedDevices: true);
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 'token',
          userUuid: 'owner',
          role: 'User',
          active: true,
        ),
      );
      final previews = <DashboardPanel>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardTileEditor(
            model: model,
            language: 'en',
            position: (x: 0, y: 0, w: 6, h: 4),
            inspect: (_) async => DashboardSourceSchema.fromDefinition({
              'type': 'object',
              'fields': {
                'readings': {
                  'type': 'array',
                  'items': {
                    'type': 'float',
                    'unit': 'Cel',
                    'min': -100,
                    'max': 100,
                  },
                },
              },
            }),
            preview: (tile) {
              previews.add(tile);
              return const Text('Preview data');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(model.owners, ['mine']);
      expect(model.expanded, isEmpty);
      expect(find.text('Greenhouse'), findsOneWidget);
      expect(find.text('Other farm'), findsNothing);

      final form = find.byKey(const ValueKey('dashboard-editor-form'));
      final preview = find.byKey(const ValueKey('dashboard-editor-preview'));
      expect(
        tester.getSize(form).width,
        closeTo(tester.getSize(preview).width, 1),
      );

      final title = find.widgetWithText(TextField, 'Tile title');
      final heading = find.text('Add a chart');
      expect(
        tester.getTopLeft(title).dy,
        greaterThan(tester.getBottomLeft(heading).dy),
      );
      expect(
        tester.getTopLeft(title).dx,
        closeTo(tester.getTopLeft(heading).dx, 1),
      );
      await tester.enterText(title, 'Greenhouse temperature');

      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      expect(model.deviceOffsets.last, greaterThan(0));
      expect(find.text('Greenhouse'), findsNothing);
      await tester.tap(find.byTooltip('Previous'));
      await tester.pumpAndSettle();
      expect(model.deviceOffsets.last, 0);
      expect(find.text('Greenhouse'), findsOneWidget);

      final filter = find.widgetWithText(CatalogButton, 'Filters');
      final deviceSearch = find.byKey(
        const ValueKey('dashboard-device-search'),
      );
      expect(
        tester.getCenter(filter).dy,
        closeTo(tester.getCenter(deviceSearch).dy, 12),
      );
      expect(find.widgetWithText(CatalogButton, 'Other devices'), findsNothing);
      Future<void> chooseOwner(String label) async {
        final choice = find.widgetWithText(CatalogButton, label);
        if (choice.evaluate().isEmpty) {
          await tester.tap(filter);
          await tester.pumpAndSettle();
        }
        await tester.tap(choice);
        await tester.pumpAndSettle();
      }

      await chooseOwner('Other devices');
      expect(find.text('Other farm'), findsOneWidget);
      expect(find.text('Greenhouse'), findsNothing);
      expect(model.expanded, isEmpty);
      await chooseOwner('My devices');
      await tester.enterText(
        find.descendant(of: deviceSearch, matching: find.byType(TextField)),
        'Green',
      );
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(model.searches.last, 'Green');
      expect(model.expanded, isEmpty);

      await tester.tap(find.widgetWithText(ListTile, 'Greenhouse'));
      await tester.pumpAndSettle();
      expect(model.expanded, ['greenhouse']);
      expect(find.text('Output · Up to 64 records'), findsWidgets);
      expect(find.text('Disabled'), findsNothing);
      expect(find.text('Unconfigured'), findsNothing);

      final topics = [
        for (final name in ['temperature', 'pressure', 'humidity'])
          tester.getTopLeft(find.byKey(ValueKey(name))),
      ];
      expect(topics[0].dy, topics[1].dy);
      expect(topics[1].dy, topics[2].dy);
      expect(topics[0].dx, lessThan(topics[1].dx));
      expect(topics[1].dx, lessThan(topics[2].dx));

      final topicPages = find.byKey(
        const ValueKey('dashboard-topic-pages:greenhouse'),
      );
      await tester.ensureVisible(topicPages);
      await tester.tap(
        find.descendant(of: topicPages, matching: find.byTooltip('Next')),
      );
      await tester.pumpAndSettle();
      expect(model.ioOffsets.last, greaterThan(0));
      expect(find.byKey(const ValueKey('temperature')), findsNothing);
      await tester.ensureVisible(topicPages);
      await tester.tap(
        find.descendant(of: topicPages, matching: find.byTooltip('Previous')),
      );
      await tester.pumpAndSettle();
      expect(model.ioOffsets.last, 0);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard-topic-search:greenhouse')),
          matching: find.byType(TextField),
        ),
        'temp',
      );
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(model.ioSearches.last, 'temp');
      expect(model.ioOffsets.last, 0);

      await tester.tap(find.byKey(const ValueKey('temperature')));
      await tester.pumpAndSettle();
      expect(previews.last.sources.single.fieldPath, 'readings');
      expect(previews.last.type, 'timeseries');
      expect(previews.last.title, 'Greenhouse temperature');
      expect(previews.last.showTime, isTrue);
      expect(previews.last.showSource, isFalse);
      expect(previews.last.toJson()['show_source'], isFalse);

      final timeSeries = find.widgetWithText(TextButton, 'Time series');
      expect(
        find.descendant(
          of: timeSeries,
          matching: find.byIcon(Icons.show_chart),
        ),
        findsOneWidget,
      );
      expect(
        tester.getCenter(timeSeries).dy,
        lessThan(tester.getCenter(find.text('Preview data')).dy),
      );
      await tester.tap(timeSeries);
      await tester.pumpAndSettle();
      final picker = find.byType(DashboardVisualizationPicker);
      expect(tester.getRect(picker).width, greaterThan(800));
      final histogram = find.widgetWithText(
        ListTile,
        'Histogram (distribution)',
      );
      expect(tester.widget<ListTile>(histogram).enabled, isTrue);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Pie chart'))
            .enabled,
        isTrue,
      );
      await tester.tap(
        find.descendant(of: picker, matching: find.byTooltip('Close')),
      );
      await tester.pumpAndSettle();

      final latest = find.widgetWithText(CheckboxListTile, 'Last value only');
      expect(latest, findsNothing);
      await _selectEditorTab(tester, 'selected');
      expect(find.text('Preview data'), findsOneWidget);
      expect(deviceSearch, findsNothing);
      await tester.ensureVisible(latest);
      await tester.pumpAndSettle();
      await tester.tap(latest);
      await tester.pumpAndSettle();
      expect(previews.last.type, 'histogram');
      expect(previews.last.uuid, previews.first.uuid);
      expect(previews.last.unit, isNull);
      expect(previews.last.min, isNull);
      expect(previews.last.max, isNull);
      await _selectEditorTab(tester, 'devices');
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(
                  const ValueKey('dashboard-topic-search:greenhouse'),
                ),
                matching: find.byType(TextField),
              ),
            )
            .controller
            ?.text,
        'temp',
      );
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('temperature')))
            .value,
        isTrue,
      );
      await _selectEditorTab(tester, 'settings');
      expect(deviceSearch, findsNothing);
      expect(latest, findsNothing);
      expect(find.widgetWithText(WorkspaceSwitch, 'Show time'), findsNothing);
      expect(
        find.widgetWithText(WorkspaceSwitch, 'Show source'),
        findsOneWidget,
      );
      final chart = find.widgetWithText(TextButton, 'Histogram (distribution)');
      await tester.tap(chart);
      await tester.pumpAndSettle();
      final table = find.widgetWithText(ListTile, 'Sample table');
      await tester.ensureVisible(table);
      await tester.pumpAndSettle();
      await tester.tap(table);
      await tester.pumpAndSettle();
      final showTime = find.widgetWithText(WorkspaceSwitch, 'Show time');
      final showSource = find.widgetWithText(WorkspaceSwitch, 'Show source');
      expect(tester.widget<WorkspaceSwitch>(showTime).value, isTrue);
      expect(tester.widget<WorkspaceSwitch>(showSource).value, isFalse);
      await tester.ensureVisible(showTime);
      await tester.pumpAndSettle();
      await tester.tap(showTime);
      await tester.pumpAndSettle();
      await tester.ensureVisible(showSource);
      await tester.pumpAndSettle();
      await tester.tap(showSource);
      await tester.pumpAndSettle();
      expect(previews.last.showTime, isFalse);
      expect(previews.last.showSource, isTrue);

      final tableChart = find.widgetWithText(TextButton, 'Sample table');
      await tester.tap(tableChart);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Logs'));
      await tester.pumpAndSettle();
      expect(previews.last.type, 'logs');
      expect(tester.widget<WorkspaceSwitch>(showTime).value, isFalse);
      expect(tester.widget<WorkspaceSwitch>(showSource).value, isTrue);
      await tester.ensureVisible(showTime);
      await tester.pumpAndSettle();
      await tester.tap(showTime);
      await tester.pumpAndSettle();
      expect(previews.last.showTime, isTrue);
      expect(previews.last.showSource, isTrue);
      expect(find.text('Preview data'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the chart picker is reachable on a narrow editor without preview',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = _EditorModel();
      addTearDown(model.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: DashboardTileEditor(
            model: model,
            language: 'en',
            position: (x: 0, y: 0, w: 6, h: 4),
            inspect: (_) async =>
                const DashboardSourceSchema(dataType: 'float'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final heading = find.text('Add a chart');
      final title = find.widgetWithText(TextField, 'Tile title');
      final chart = find.widgetWithText(TextButton, 'Time series');
      expect(
        tester.getTopLeft(title).dy,
        greaterThan(tester.getTopLeft(heading).dy),
      );
      expect(
        tester.getTopLeft(chart).dy,
        greaterThan(tester.getTopLeft(title).dy),
      );
      await tester.tap(chart);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardVisualizationPicker), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('image format opens with PNG and previews JPEG before Apply', (
    tester,
  ) async {
    final model = _EditorModel();
    addTearDown(model.dispose);
    final previews = <DashboardPanel>[];
    DashboardTileEdit? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<DashboardTileEdit>(
                context: context,
                builder: (context) => DashboardTileEditor(
                  model: model,
                  language: 'en',
                  position: (x: 0, y: 0, w: 6, h: 4),
                  panel: const DashboardPanel(
                    uuid: 'tile',
                    title: 'Camera',
                    type: 'image',
                    x: 0,
                    y: 0,
                    w: 6,
                    h: 4,
                    sources: [DashboardSource(unitIoUuid: 'camera')],
                  ),
                  inspect: (_) async =>
                      const DashboardSourceSchema(dataType: 'string'),
                  preview: (tile) {
                    previews.add(tile);
                    return const Text('Preview data');
                  },
                ),
              );
            },
            child: const Text('Edit image'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit image'));
    await tester.pumpAndSettle();
    expect(previews.last.imageFormat, DashboardImageFormat.png);
    await _selectEditorTab(tester, 'settings');
    final format = find.widgetWithText(TextButton, 'PNG');
    await tester.ensureVisible(format);
    await tester.tap(format);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'JPEG'));
    await tester.pumpAndSettle();

    expect(previews.last.imageFormat, DashboardImageFormat.jpeg);
    expect(result, isNull);
    await tester.tap(find.widgetWithText(CatalogButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(result?.tile?.toJson()['image_format'], 'jpeg');
    expect(result?.tile?.sources.single.lastOnly, isTrue);
  });

  testWidgets('color edits preview and apply a validated gradient', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = _EditorModel();
    addTearDown(model.dispose);
    final previews = <DashboardPanel>[];
    DashboardTileEdit? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<DashboardTileEdit>(
                context: context,
                builder: (context) => DashboardTileEditor(
                  model: model,
                  language: 'en',
                  position: (x: 0, y: 0, w: 6, h: 4),
                  panel: const DashboardPanel(
                    uuid: 'tile',
                    title: 'Temperature',
                    type: 'timeseries',
                    x: 0,
                    y: 0,
                    w: 6,
                    h: 4,
                    showSource: true,
                    colors: DashboardColors(start: '#123456'),
                    sources: [DashboardSource(unitIoUuid: 'temperature')],
                  ),
                  inspect: (_) async =>
                      const DashboardSourceSchema(dataType: 'float'),
                  preview: (tile) {
                    previews.add(tile);
                    return const Text('Preview data');
                  },
                ),
              );
            },
            child: const Text('Edit tile'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit tile'));
    await tester.pumpAndSettle();
    expect(previews.last.colors?.start, '#123456');
    expect(previews.last.colors?.end, isNull);
    expect(previews.last.showSource, isTrue);
    await _selectEditorTab(tester, 'settings');

    final scroll = find
        .descendant(
          of: find.byType(DashboardTileEditor),
          matching: find.byType(Scrollable),
        )
        .first;
    final colorMode = find.widgetWithText(TextButton, 'Single color');
    await tester.scrollUntilVisible(colorMode, 150, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(colorMode);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Gradient'));
    await tester.pumpAndSettle();

    final start = find.widgetWithText(TextField, 'Color at minimum');
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    await tester.enterText(start, 'bad');
    await tester.tap(find.widgetWithText(CatalogButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('Enter colors in #RRGGBB format.'), findsWidgets);

    await tester.enterText(start, '12abef');
    await tester.pumpAndSettle();
    final mint = find.byTooltip('Mint · #7EDAB4').last;
    await tester.ensureVisible(mint);
    await tester.pumpAndSettle();
    await tester.tap(mint);
    await tester.pumpAndSettle();
    expect(previews.last.colors?.start, '#12ABEF');
    expect(previews.last.colors?.end, '#7EDAB4');
    await tester.tap(find.widgetWithText(CatalogButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(result?.tile?.colors?.toJson(), {
      'start': '#12ABEF',
      'end': '#7EDAB4',
    });
  });

  testWidgets('an object calculation keeps its progress bar while editing', (
    tester,
  ) async {
    final model = _EditorModel();
    addTearDown(model.dispose);
    DashboardTileEdit? result;
    const formula =
        '100 * (memory.ram_size - memory.ram_free) / memory.ram_size';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<DashboardTileEdit>(
                context: context,
                builder: (_) => DashboardTileEditor(
                  model: model,
                  language: 'en',
                  position: (x: 0, y: 0, w: 6, h: 4),
                  panel: const DashboardPanel(
                    uuid: 'tile',
                    title: 'RAM used',
                    type: 'bargauge',
                    x: 0,
                    y: 0,
                    w: 6,
                    h: 4,
                    unit: '%',
                    min: 0,
                    max: 100,
                    xTransform: DashboardValueTransform(formula: formula),
                    sources: [DashboardSource(unitIoUuid: 'state')],
                  ),
                  inspect: (_) async => const DashboardSourceSchema(
                    dataType: 'object',
                    fields: [
                      DashboardField(path: 'memory.ram_free', dataType: 'int'),
                      DashboardField(path: 'memory.ram_size', dataType: 'int'),
                    ],
                  ),
                ),
              );
            },
            child: const Text('Edit RAM'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit RAM'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CatalogButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(result?.tile?.type, 'bargauge');
    expect(result?.tile?.xTransform?.formula, formula);
  });

  testWidgets('formula label and help stay clear of the input on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = _EditorModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          inputDecorationTheme: const InputDecorationTheme(
            isCollapsed: true,
            isDense: true,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: DashboardTileEditor(
          model: model,
          language: 'en',
          position: (x: 0, y: 0, w: 6, h: 4),
          panel: const DashboardPanel(
            uuid: 'tile',
            title: 'RAM used',
            type: 'bargauge',
            x: 0,
            y: 0,
            w: 6,
            h: 4,
            xTransform: DashboardValueTransform(
              formula: r'$.memory.ram_size - $.memory.ram_free',
            ),
            sources: [DashboardSource(unitIoUuid: 'state')],
          ),
          inspect: (_) async => const DashboardSourceSchema(
            dataType: 'object',
            fields: [
              DashboardField(path: 'memory.ram_free', dataType: 'int'),
              DashboardField(path: 'memory.ram_size', dataType: 'int'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _selectEditorTab(tester, 'settings');

    final formula = find.descendant(
      of: find.byKey(const ValueKey('dashboard-transform-x-formula')),
      matching: find.byType(EditableText),
    );
    await tester.ensureVisible(formula);
    await tester.pumpAndSettle();
    final label = find.text('X formula');
    final helper = find.textContaining('Object field paths');
    expect(tester.getRect(label).bottom, lessThan(tester.getRect(formula).top));
    expect(
      tester.getRect(helper).top,
      greaterThan(tester.getRect(formula).bottom),
    );
    expect(tester.getSize(helper).height, greaterThan(25));

    await tester.enterText(formula, 'unknown(N)');
    await tester.pumpAndSettle();
    final error = find.textContaining('Enter an expression with field paths');
    expect(
      tester.getRect(error).top,
      greaterThan(tester.getRect(formula).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('formula field suggestions use the selected object scope', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = _EditorModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardTileEditor(
          model: model,
          language: 'en',
          position: (x: 0, y: 0, w: 6, h: 4),
          panel: const DashboardPanel(
            uuid: 'tile',
            title: 'Levels',
            type: 'timeseries',
            x: 0,
            y: 0,
            w: 6,
            h: 4,
            xTransform: DashboardValueTransform(formula: r'$.levels.high'),
            sources: [DashboardSource(unitIoUuid: 'state')],
          ),
          inspect: (_) async => const DashboardSourceSchema(
            dataType: 'object',
            fields: [
              DashboardField(path: 'levels', dataType: 'object'),
              DashboardField(path: 'levels.high', dataType: 'float'),
              DashboardField(path: 'levels.low', dataType: 'int'),
              DashboardField(path: 'levels.label', dataType: 'text'),
              DashboardField(path: 'outside', dataType: 'int'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _selectEditorTab(tester, 'settings');

    final input = find.descendant(
      of: find.byKey(const ValueKey('dashboard-transform-x-formula')),
      matching: find.byType(EditableText),
    );
    EditableText editor() => tester.widget<EditableText>(input);
    Finder suggestion(String path) => find.widgetWithText(ListTile, path);
    final insert = find.text('Insert field');
    Future<void> openFields() async {
      expect(insert, findsOneWidget);
      await tester.ensureVisible(insert);
      await tester.pumpAndSettle();
      await tester.tap(insert, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }

    await tester.ensureVisible(input);
    await tester.enterText(input, '0 + replace + 1');
    editor().controller.selection = const TextSelection(
      baseOffset: 4,
      extentOffset: 11,
    );
    await tester.pumpAndSettle();
    await openFields();
    expect(suggestion(r'$.levels.low'), findsOneWidget);
    expect(suggestion(r'$.levels.label'), findsNothing);
    expect(suggestion(r'$.outside'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search fields'),
      'high',
    );
    await tester.pumpAndSettle();
    expect(suggestion(r'$.levels.low'), findsNothing);
    await tester.tap(
      suggestion(r'$.levels.high'),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(editor().controller.text, r'0 + $.levels.high + 1');
    expect(
      editor().controller.selection,
      TextSelection.collapsed(offset: 4 + r'$.levels.high'.length),
    );
    expect(editor().focusNode.hasFocus, isTrue);

    await _selectEditorTab(tester, 'selected');
    await tester.tap(find.widgetWithText(TextButton, 'Whole value'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'levels · Object'));
    await tester.pumpAndSettle();
    await _selectEditorTab(tester, 'settings');
    await tester.ensureVisible(input);
    await tester.enterText(input, ' * 2');
    editor().controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pumpAndSettle();
    await openFields();
    expect(suggestion(r'$.levels.low'), findsNothing);
    expect(suggestion(r'$.outside'), findsNothing);
    await tester.tap(suggestion(r'$.low'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(editor().controller.text, r'$.low * 2');
    expect(
      editor().controller.selection,
      const TextSelection.collapsed(offset: 5),
    );
    expect(editor().focusNode.hasFocus, isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(editor().controller.text, ' * 2');
  });

  testWidgets('XY settings save independent formula and compatible unit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1240, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = _EditorModel();
    addTearDown(model.dispose);
    final previews = <DashboardPanel>[];
    DashboardTileEdit? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<DashboardTileEdit>(
                context: context,
                builder: (_) => DashboardTileEditor(
                  model: model,
                  language: 'en',
                  position: (x: 0, y: 0, w: 6, h: 4),
                  panel: const DashboardPanel(
                    uuid: 'tile',
                    title: 'Station readings',
                    type: 'xychart',
                    x: 0,
                    y: 0,
                    w: 6,
                    h: 4,
                    sources: [
                      DashboardSource(unitIoUuid: 'pressure'),
                      DashboardSource(unitIoUuid: 'temperature'),
                    ],
                  ),
                  inspect: (uuid) async => DashboardSourceSchema(
                    dataType: 'float',
                    unit: uuid == 'pressure' ? 'Pa' : 'Cel',
                  ),
                  preview: (tile) {
                    previews.add(tile);
                    return const Text('Preview data');
                  },
                ),
              );
            },
            child: const Text('Edit chart'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit chart'));
    await tester.pumpAndSettle();
    await _selectEditorTab(tester, 'settings');
    await tester.runAsync(() async {
      await DashboardUnits.load();
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();

    Future<void> selectMode(String axis, String mode) async {
      final selector = find.byKey(ValueKey('dashboard-transform-$axis-mode'));
      await tester.ensureVisible(selector);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: selector, matching: find.byType(TextButton)),
      );
      await tester.pumpAndSettle();
      final choice = find.widgetWithText(MenuItemButton, mode);
      expect(tester.widget<MenuItemButton>(choice).onPressed, isNotNull);
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();
    }

    await selectMode('x', 'Formula');
    final formula = find.descendant(
      of: find.byKey(const ValueKey('dashboard-transform-x-formula')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(formula).decoration?.prefixText, 'X = ');
    await tester.ensureVisible(formula);
    await tester.enterText(formula, 'unknown(N)');
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an expression with N'), findsWidgets);
    expect(previews.last.xTransform, isNull);
    await tester.enterText(formula, '( - 1) / (N + 1)');
    tester.widget<TextField>(formula).controller!.selection =
        const TextSelection.collapsed(offset: 1);
    final insertN = find.text('Insert N');
    await tester.ensureVisible(insertN);
    await tester.pumpAndSettle();
    await tester.tap(insertN);
    await tester.pumpAndSettle();
    expect(previews.last.xTransform?.formula, '(N - 1) / (N + 1)');

    await selectMode('y', 'Unit conversion');
    final unit = find.byKey(const ValueKey('dashboard-transform-y-unit'));
    await tester.ensureVisible(unit);
    await tester.pumpAndSettle();
    await tester.tap(unit);
    await tester.pumpAndSettle();
    final search = find.widgetWithText(TextField, 'Name or UCUM code');
    await tester.enterText(search, 'mm[Hg]');
    await tester.pumpAndSettle();
    expect(find.text('No compatible units'), findsOneWidget);
    await tester.enterText(search, 'K');
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(ListTile, dashboardUnitChoice('K', 'en')),
    );
    await tester.pumpAndSettle();
    expect(previews.last.yTransform?.unit, 'K');

    await tester.tap(find.widgetWithText(CatalogButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(result?.tile?.toJson()['x_transform'], {
      'formula': '(N - 1) / (N + 1)',
    });
    expect(result?.tile?.toJson()['y_transform'], {'unit': 'K'});
  });

  for (final (label, type, fieldPath, formula) in [
    ('Time series', 'timeseries', null, 'memory.ram_size - memory.ram_free'),
    ('Bars over time', 'barchart', 'memory', r'$.ram_size - $.ram_free'),
  ]) {
    testWidgets('$label can be selected before writing an object formula', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = _StateEditorModel();
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 'token',
          userUuid: 'owner',
          role: 'User',
          active: true,
        ),
      );
      DashboardTileEdit? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<DashboardTileEdit>(
                  context: context,
                  builder: (_) => DashboardTileEditor(
                    model: model,
                    language: 'en',
                    position: (x: 0, y: 0, w: 6, h: 4),
                    inspect: (_) async => const DashboardSourceSchema(
                      dataType: 'object',
                      fields: [
                        DashboardField(path: 'memory', dataType: 'object'),
                        DashboardField(
                          path: 'memory.ram_free',
                          dataType: 'int',
                        ),
                        DashboardField(
                          path: 'memory.ram_size',
                          dataType: 'int',
                        ),
                      ],
                    ),
                    preview: (_) => const Text('Preview data'),
                  ),
                );
              },
              child: const Text('New chart'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('New chart'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Greenhouse'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('state')));
      await tester.pumpAndSettle();
      if (fieldPath != null) {
        await _selectEditorTab(tester, 'selected');
        await tester.tap(find.widgetWithText(TextButton, 'Whole value'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(MenuItemButton, 'memory · Object'),
        );
        await tester.pumpAndSettle();
      }

      await tester.tap(find.widgetWithText(TextButton, 'Sample table'));
      await tester.pumpAndSettle();
      final chart = find.widgetWithText(ListTile, label);
      expect(tester.widget<ListTile>(chart).enabled, isTrue);
      await tester.tap(chart);
      await tester.pumpAndSettle();

      final save = find.widgetWithText(CatalogButton, 'Add');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(
        find.textContaining(
          'Choose Formula in Settings to calculate a number from the object.',
        ),
        findsWidgets,
      );

      await _selectEditorTab(tester, 'settings');
      final xMode = find.byKey(const ValueKey('dashboard-transform-x-mode'));
      await tester.ensureVisible(xMode);
      await tester.tap(xMode);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, 'Formula'));
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byKey(const ValueKey('dashboard-transform-x-formula')),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(field);
      await tester.enterText(field, formula);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(result?.tile?.type, type);
      expect(result?.tile?.sources.single.unitIoUuid, 'state');
      expect(result?.tile?.sources.single.fieldPath, fieldPath);
      expect(result?.tile?.xTransform?.formula, formula);
    });
  }
}

Future<void> _selectEditorTab(WidgetTester tester, String tab) async {
  await tester.tap(find.byKey(ValueKey('dashboard-editor-tab-$tab')));
  await tester.pumpAndSettle();
}

Future<GoRouter> _openPipeEditor(
  WidgetTester tester,
  _PipeEditorModel model, {
  double width = 1100,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(model.dispose);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<DashboardTileEdit>(
              context: context,
              builder: (_) => DashboardTileEditor(
                model: model,
                language: 'en',
                position: (x: 0, y: 0, w: 6, h: 4),
                inspect: (_) async =>
                    const DashboardSourceSchema(dataType: 'float'),
                panel: const DashboardPanel(
                  uuid: 'chart',
                  title: 'Saved',
                  type: 'timeseries',
                  x: 0,
                  y: 0,
                  w: 6,
                  h: 4,
                  sources: [DashboardSource(unitIoUuid: 'saved')],
                ),
              ),
            ),
            child: const Text('Open editor'),
          ),
        ),
      ),
      GoRoute(
        path: '/units/:unit/io/:io',
        builder: (_, state) => Scaffold(body: Text(state.uri.toString())),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.tap(find.text('Open editor'));
  await tester.pumpAndSettle();
  return router;
}

class _PipeEditorModel extends _EditorModel {
  _PipeEditorModel() {
    vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 'token',
        userUuid: 'owner',
        active: true,
      ),
    );
  }

  final reads = <String>[];
  Future<UnitIo> Function(String) resolve = (id) async => _io('garage', id);

  @override
  Future<UnitIo> readUnitIo(String uuid) {
    reads.add(uuid);
    return resolve(uuid);
  }
}

class _EditorModel extends AppModel {
  _EditorModel({this.paginatedDevices = false})
    : super(store: MemoryVaultStore());

  final bool paginatedDevices;
  final owners = <String>[];
  final searches = <String>[];
  final deviceOffsets = <int>[];
  final expanded = <String>[];
  final ioSearches = <String>[];
  final ioOffsets = <int>[];

  @override
  Future<({int count, List<Unit> units})> listUnits({
    required int offset,
    required int limit,
    UnitQuery? query,
    String? creatorUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) async {
    owners.add(query!.owner);
    searches.add(query.text);
    deviceOffsets.add(offset);
    final devices = [
      _device('greenhouse', 'Greenhouse', 'owner'),
      if (paginatedDevices)
        for (var index = 0; index < limit; index++)
          _device('device-$index', 'Device $index', 'owner'),
    ].where((device) => device.name.contains(query.text)).toList();
    return (
      count: devices.length,
      units: devices.skip(offset).take(limit).toList(),
    );
  }

  @override
  Future<({int count, List<Unit> units})> listDashboardSharedUnits({
    required int offset,
    required int limit,
    required String search,
  }) async => (count: 1, units: [_device('farm', 'Other farm', 'other')]);

  @override
  Future<({int count, List<UnitIo> ios})> listDashboardIos(
    String unitUuid, {
    required int offset,
    required int limit,
    String search = '',
  }) async {
    expanded.add(unitUuid);
    ioSearches.add(search);
    ioOffsets.add(offset);
    final ios = [
      _io(unitUuid, 'temperature'),
      _io(unitUuid, 'pressure'),
      _io(unitUuid, 'humidity'),
      if (paginatedDevices)
        for (var index = 0; index < limit; index++)
          _io(unitUuid, 'topic-$index'),
      _io(unitUuid, 'Disabled', active: false),
      _io(unitUuid, 'Unconfigured', configured: false),
    ].where((io) => io.topic.contains(search)).toList();
    return (count: ios.length, ios: ios.skip(offset).take(limit).toList());
  }
}

class _StateEditorModel extends _EditorModel {
  @override
  Future<({int count, List<UnitIo> ios})> listDashboardIos(
    String unitUuid, {
    required int offset,
    required int limit,
    String search = '',
  }) async => (count: 1, ios: [_io(unitUuid, 'state')]);
}

Unit _device(String uuid, String name, String owner) => Unit(
  uuid: uuid,
  iconUuid: '',
  visibility: 'Private',
  name: name,
  created: '',
  auto: false,
  branch: '',
  updated: '',
  creatorUuid: owner,
  repoUuid: '',
);

UnitIo _io(
  String unitUuid,
  String topic, {
  bool active = true,
  bool configured = true,
  String creator = 'owner',
}) => UnitIo(
  uuid: topic,
  type: 'Output',
  visibility: 'Private',
  rewritable: false,
  topic: topic,
  updated: '',
  pipeActive: active,
  created: '',
  unitUuid: unitUuid,
  creatorUuid: creator,
  pipeYml: configured
      ? '{"processing_policy":{"policy_type":"NRecords","n_records_count":64}}'
      : null,
);
