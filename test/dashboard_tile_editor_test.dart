import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_tile_editor.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_visualization_picker.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_view.dart';

void main() {
  testWidgets(
    'devices load lazily and numeric arrays preview without overrides',
    (tester) async {
      tester.view.physicalSize = const Size(1024, 880);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = _EditorModel();
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 'token',
          userUuid: 'owner',
          role: 'User',
          active: true,
          grafana: false,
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

      await tester.tap(find.widgetWithText(CatalogButton, 'Other devices'));
      await tester.pumpAndSettle();
      expect(find.text('Other farm'), findsOneWidget);
      expect(find.text('Greenhouse'), findsNothing);
      expect(model.expanded, isEmpty);
      await tester.tap(find.widgetWithText(CatalogButton, 'My devices'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(CatalogSearchField),
          matching: find.byType(TextField),
        ),
        'Green',
      );
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(model.searches.last, 'Green');
      expect(model.expanded, isEmpty);

      await tester.tap(find.widgetWithText(ListTile, 'Greenhouse'));
      await tester.pumpAndSettle();
      expect(model.expanded, ['greenhouse']);
      expect(find.text('Output · Up to 64 records'), findsOneWidget);
      expect(find.text('Disabled'), findsNothing);
      expect(find.text('Unconfigured'), findsNothing);

      await tester.tap(find.widgetWithText(CheckboxListTile, 'temperature'));
      await tester.pumpAndSettle();
      expect(previews.last.sources.single.fieldPath, 'readings');
      expect(previews.last.type, 'timeseries');

      await tester.tap(find.widgetWithText(TextButton, 'Time series'));
      await tester.pumpAndSettle();
      final picker = find.byType(DashboardVisualizationPicker);
      expect(tester.getRect(picker).width, greaterThan(800));
      final histogram = find.widgetWithText(
        ListTile,
        'Histogram (distribution)',
      );
      expect(tester.widget<ListTile>(histogram).enabled, isTrue);
      await tester.tap(
        find.descendant(of: picker, matching: find.byTooltip('Close')),
      );
      await tester.pumpAndSettle();

      final latest = find.widgetWithText(CheckboxListTile, 'Last value only');
      await tester.ensureVisible(latest);
      await tester.tap(latest);
      await tester.pumpAndSettle();
      expect(previews.last.type, 'histogram');
      expect(previews.last.uuid, previews.first.uuid);
      expect(previews.last.unit, isNull);
      expect(previews.last.min, isNull);
      expect(previews.last.max, isNull);
      expect(find.text('Preview data'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _EditorModel extends AppModel {
  _EditorModel() : super(store: MemoryVaultStore());

  final owners = <String>[];
  final searches = <String>[];
  final expanded = <String>[];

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
    return (count: 1, units: [_device('greenhouse', 'Greenhouse', 'owner')]);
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
  }) async {
    expanded.add(unitUuid);
    return (
      count: 3,
      ios: [
        _io(unitUuid, 'temperature'),
        _io(unitUuid, 'Disabled', active: false),
        _io(unitUuid, 'Unconfigured', configured: false),
      ],
    );
  }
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
  creatorUuid: 'owner',
  pipeYml: configured
      ? '{"processing_policy":{"policy_type":"NRecords","n_records_count":64}}'
      : null,
);
