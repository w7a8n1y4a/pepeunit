import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/dashboards/dashboard.dart';
import 'package:pepeunit_client/dashboards/dashboard_control_values.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_control_editor.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_control_tile.dart';
import 'package:pepeunit_client/features/dashboards/dashboard_tile_editor.dart';
import 'package:pepeunit_client/features/units/unit_io_send_panel.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/units/unit.dart';
import 'package:pepeunit_client/units/unit_view.dart';

const _variantSchema = UnitIoSchema(
  yaml: 'control:\n  type: object',
  valueTypeYaml: 'type: object',
  valueType: {
    'type': 'object',
    'variants': {
      'reset': <String, Object?>{},
      'set': {
        'value': {'type': 'int', 'min': 3, 'max': 10},
        'description': {'type': 'string', 'optional': true},
      },
    },
  },
);

const _exampleSchema = UnitIoSchema(
  yaml: 'zigbee_command:\n  codec: json',
  valueTypeYaml: 'type: object',
  valueType: {
    'type': 'object',
    'examples': {
      'Get network state': {'type': 'get_state'},
      'Close pairing': {'type': 'permit_join', 'seconds': 0},
    },
  },
);

void main() {
  test('command suggestions use variant actions and topic codecs', () {
    final variants = dashboardControlDefaults(_variantSchema, 'control', 'en');
    expect(variants.buttons.map((button) => jsonDecode(button.payload)), [
      {'action': 'reset'},
      {'action': 'set', 'value': 3},
    ]);

    const enumType = {
      'type': 'string',
      'enum': ['warm', 'cold'],
    };
    final utf8 = dashboardControlDefaults(
      const UnitIoSchema(
        yaml: 'control:\n  type: string',
        valueTypeYaml: '',
        valueType: enumType,
      ),
      'control',
      'en',
    );
    final json = dashboardControlDefaults(
      const UnitIoSchema(
        yaml: 'control:\n  codec: json',
        valueTypeYaml: '',
        valueType: enumType,
      ),
      'control',
      'en',
    );
    expect(utf8.buttons.map((button) => button.payload), ['warm', 'cold']);
    expect(json.buttons.map((button) => button.payload), ['"warm"', '"cold"']);

    final toggle = dashboardControlDefaults(
      const UnitIoSchema(
        yaml: '',
        valueTypeYaml: '',
        valueType: {'type': 'bool'},
      ),
      'control',
      'en',
    );
    expect(toggle.toggle, isTrue);
    expect(toggle.buttons.map((button) => button.payload), ['false', 'true']);
  });

  test('named examples supply complete dashboard button payloads', () {
    final commands = dashboardControlDefaults(
      _exampleSchema,
      'zigbee_command',
      'en',
    );
    expect(commands.mode, 'buttons');
    expect(commands.buttons.map((button) => button.label), [
      'Get network state',
      'Close pairing',
    ]);
    expect(commands.buttons.map((button) => jsonDecode(button.payload)), [
      {'type': 'get_state'},
      {'type': 'permit_join', 'seconds': 0},
    ]);

    final encoder = dashboardControlDefaults(
      const UnitIoSchema(
        yaml: 'encoder_action:\n  codec: utf8',
        valueTypeYaml: 'type: string',
        valueType: {
          'type': 'string',
          'enum': ['Left', 'Right', 'One'],
          'examples': {'Turn left': 'Left', 'Click': 'One'},
        },
      ),
      'encoder_action',
      'en',
    );
    expect(encoder.mode, 'buttons');
    expect(encoder.buttons.map((button) => (button.label, button.payload)), [
      ('Turn left', 'Left'),
      ('Click', 'One'),
    ]);
  });

  testWidgets(
    'server-encoded examples keep full-width integers through sending',
    (tester) async {
      const maximum = '{"value":9223372036854775807}';
      const minimum = '{"value":-9223372036854775808}';
      final schema = UnitIoSchema.fromJson({
        'yaml': 'counter:\n  codec: json',
        'value_type_yaml': 'type: object',
        'value_type': {
          'type': 'object',
          'examples': {
            'Set maximum': {'value': 9.223372036854776e18},
            'Set minimum': {'value': -9.223372036854776e18},
          },
        },
        'example_payloads': {'Set minimum': minimum, 'Set maximum': maximum},
      });
      final buttons = dashboardControlDefaults(schema, 'counter', 'en').buttons;
      expect(buttons.map((button) => button.payload), [minimum, maximum]);
      expect(
        dashboardControlMessagePayload(buttons.last.payload, 'json'),
        maximum,
      );

      final model = _ControlsModel();
      model.vault.language = 'en';
      addTearDown(model.dispose);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(
            home: Scaffold(
              body: UnitIoSendPanel(
                io: _ControlsModel.input('counter', uuid: 'input'),
                schema: schema,
              ),
            ),
          ),
        ),
      );

      final editor = tester.widget<EditableText>(find.byType(EditableText));
      expect(editor.controller.text, minimum);
      await tester.tap(find.text('Load an example'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set maximum'));
      await tester.pumpAndSettle();
      expect(editor.controller.text, maximum);
      expect(model.sent, isEmpty);

      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(model.sent.single.input, 'input');
      expect(model.sent.single.payload, maximum);
    },
  );

  testWidgets('the linked input in Commands opens its DataPipe details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final model = _ControlsModel();
    addTearDown(model.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              child: const Text('Open editor'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => DashboardControlEditor(
                  model: model,
                  language: 'en',
                  position: (x: 0, y: 0, w: 8, h: 5),
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/units/:unit/io/:io/pipe',
          builder: (_, state) => Scaffold(body: Text(state.uri.path)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demo device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('control'));
    await tester.pumpAndSettle();

    final topicLink = find.widgetWithText(ListTile, 'control');
    await tester.tap(topicLink);
    await tester.pumpAndSettle();
    expect(find.text('/units/unit/io/input/pipe'), findsOneWidget);
    expect(model.sent, isEmpty);
    router.pop();
    await tester.pumpAndSettle();
    expect(topicLink, findsOneWidget);
  });

  testWidgets('editing a control keeps its linked commands', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final model = _ControlsModel();
    addTearDown(model.dispose);
    const linked = DashboardControlCommand(unitIoUuid: 'other', payload: '42');
    const panel = DashboardPanel(
      uuid: 'panel',
      title: 'Control',
      type: 'controls',
      x: 0,
      y: 0,
      w: 8,
      h: 5,
      control: DashboardControl(
        unitIoUuid: 'input',
        mode: 'buttons',
        buttons: [
          DashboardControlButton(
            label: 'Reset',
            payload: '{}',
            linkedCommands: [linked],
          ),
        ],
      ),
    );
    DashboardTileEdit? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<DashboardTileEdit>(
                  context: context,
                  builder: (_) => DashboardControlEditor(
                    model: model,
                    language: 'en',
                    position: (x: 0, y: 0, w: 8, h: 5),
                    panel: panel,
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
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(result?.tile?.control?.buttons.single.linkedCommands, [linked]);
    expect(result!.tile!.control!.buttons.single.color, isNull);
    expect(model.sent, isEmpty);
  });

  testWidgets(
    'coordinator firmware control works with an inactive input pipe',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const topics = [
        'env_update',
        'reset',
        'log_sync',
        'io_topics_update',
        'zigbee_command',
        'update',
      ];
      final model = _ControlsModel(
        inputs: [
          for (final topic in topics) _ControlsModel.input(topic, uuid: topic),
        ],
      );
      addTearDown(model.dispose);
      DashboardPanel? panel;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Open editor'),
                onPressed: () async {
                  final result = await showDialog<DashboardTileEdit>(
                    context: context,
                    builder: (_) => DashboardControlEditor(
                      model: model,
                      language: 'en',
                      position: (x: 0, y: 0, w: 8, h: 5),
                      panel: panel,
                    ),
                  );
                  panel = result?.tile;
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demo device'));
      await tester.pumpAndSettle();
      for (final topic in topics) {
        expect(find.text(topic), findsOneWidget);
      }
      await tester.tap(find.text('update'));
      await tester.pumpAndSettle();
      expect(find.text('Control type'), findsNothing);
      final update = find.widgetWithText(OutlinedButton, 'Update firmware');
      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(model.firmwareRequests, isEmpty);
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(panel!.control!.toJson(), {
        'unit_io_uuid': 'update',
        'mode': 'firmware-update',
        'buttons': [],
      });

      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      expect(update, findsOneWidget);
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(panel!.control!.mode, dashboardFirmwareUpdateMode);

      const tileSize = Size(200, 110);
      await _showTile(
        tester,
        model,
        const DashboardControl(
          unitIoUuid: 'reset',
          mode: 'buttons',
          buttons: [DashboardControlButton(label: 'Reset', payload: '{}')],
        ),
        language: 'ru',
        size: tileSize,
      );
      final standardSize = tester.getSize(
        find.widgetWithText(OutlinedButton, 'Reset'),
      );
      await _showTile(
        tester,
        model,
        panel!.control!,
        language: 'ru',
        size: tileSize,
      );
      expect(update, findsOneWidget);
      expect(tester.getSize(update), standardSize);
      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(model.firmwareRequests, ['update']);
      expect(model.sent, isEmpty);
      expect(model.schemaReads, isEmpty);
      expect(model.validated, isEmpty);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.liveRegion == true &&
              widget.properties.value == 'Отправлено',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('schema and added buttons get distinct stable colors', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final names = List.generate(
      dashboardControlMaxButtons - 1,
      (i) => 'option-$i',
    );
    final model = _ControlsModel()
      ..schema = UnitIoSchema(
        yaml: 'control:\n  type: string',
        valueTypeYaml: 'type: string',
        valueType: {'type': 'string', 'enum': names},
      );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardControlEditor(
            model: model,
            language: 'en',
            position: (x: 0, y: 0, w: 8, h: 5),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in [
      'Demo device',
      'control',
      'Add a button',
      'Settings',
    ]) {
      final action = find.text(label);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }

    List<String> colors() => [
      for (final label in [...names, 'Command $dashboardControlMaxButtons'])
        tester
            .widget<TextField>(find.widgetWithText(TextField, label))
            .controller!
            .text,
    ];
    final initial = colors();
    expect(initial, everyElement(matches(r'^#[A-F0-9]{6}$')));
    expect(initial.toSet(), hasLength(dashboardControlMaxButtons));
    await tester.enterText(
      find.widgetWithText(TextField, 'Tile title'),
      'New title',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Commands'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(colors(), initial);
  });

  testWidgets(
    'configuring button colors updates the preview and saves with the command',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final model = _ControlsModel();
      addTearDown(model.dispose);
      DashboardTileEdit? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Open editor'),
                onPressed: () async {
                  result = await showDialog<DashboardTileEdit>(
                    context: context,
                    builder: (context) => DashboardControlEditor(
                      model: model,
                      language: 'en',
                      position: (x: 0, y: 0, w: 8, h: 5),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Demo device'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('control'));
      await tester.pumpAndSettle();
      expect(model.sent, isEmpty);
      expect(model.validated, isEmpty);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Blue · #89C9FF').first);
      await tester.pumpAndSettle();
      final preview = find.widgetWithText(OutlinedButton, 'reset');
      expect(
        tester
            .widget<OutlinedButton>(preview)
            .style!
            .backgroundColor!
            .resolve({}),
        const Color(0xFF89C9FF),
      );
      final colorField = find.widgetWithText(TextField, 'set');
      await tester.enterText(colorField, 'invalid');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a #RRGGBB color.'), findsOneWidget);
      expect(result, isNull);
      await tester.enterText(colorField, '1122aa');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Default color').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commands'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use schema defaults'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      final tile = result!.tile!;
      expect(tile.type, 'controls');
      expect(tile.control!.unitIoUuid, 'input');
      expect(tile.control!.buttons.map((button) => button.label), [
        'reset',
        'set',
      ]);
      expect(tile.control!.buttons.map((button) => button.color), [
        null,
        '#1122AA',
      ]);
      expect(model.validated, [
        '{"action":"reset"}',
        '{"action":"set","value":3}',
      ]);
      expect(model.sent, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a narrow control editor keeps malformed byte drafts editable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(380, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final model = _ControlsModel()
      ..schema = const UnitIoSchema(
        yaml: 'control:\n  codec: raw',
        valueTypeYaml: 'type: bytes',
        valueType: {'type': 'bytes'},
      );
    addTearDown(model.dispose);
    DashboardTileEdit? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          inputDecorationTheme: const InputDecorationTheme(
            isCollapsed: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('Open editor'),
              onPressed: () async {
                result = await showDialog<DashboardTileEdit>(
                  context: context,
                  builder: (context) => DashboardControlEditor(
                    model: model,
                    language: 'en',
                    position: (x: 0, y: 0, w: 8, h: 5),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demo device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('control'));
    await tester.pumpAndSettle();

    Finder bytesField(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.label is Text &&
          (widget.decoration!.label! as Text).data == label,
    );
    final base64 = bytesField('Base64');
    final hex = bytesField('HEX');
    await tester.ensureVisible(base64);
    await tester.enterText(base64, '*unfinished*');
    await tester.pumpAndSettle();
    expect(find.text('Check the Base64 format and length.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Bytes · Base64'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bytes · HEX'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(hex).controller!.text, '*unfinished*');
    await tester.enterText(hex, '00 f');
    await tester.pumpAndSettle();
    expect(
      find.text('Enter pairs of hexadecimal digits and check the length.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(model.validated, isEmpty);
    expect(tester.takeException(), isNull);

    await tester.enterText(hex, '00 ff');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(hex, '00 fe');
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(tester.widget<TextField>(hex).controller!.text, '00 ff');

    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(result?.tile?.control?.buttons.single.payload, 'AP8=');
    expect(model.validated, ['AP8=']);
    expect(model.sent, isEmpty);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets(
    'toggle sends only the selected command and reports accepted choice',
    (tester) async {
      final model = _ControlsModel();
      addTearDown(model.dispose);
      const control = DashboardControl(
        unitIoUuid: 'input',
        mode: 'toggle',
        buttons: [
          DashboardControlButton(
            label: 'Turn off',
            payload: 'false',
            color: '#CC4422',
          ),
          DashboardControlButton(
            label: 'Turn on',
            payload: 'true',
            color: '#22CC44',
          ),
        ],
      );
      Future<void> show(bool enabled) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardControlTile(
              model: model,
              language: 'en',
              control: control,
              tileUuid: 'test',
              enabled: enabled,
            ),
          ),
        ),
      );
      final toggle = find.byType(Switch);

      await show(false);
      expect(tester.widget<Switch>(toggle).onChanged, isNull);
      expect(
        tester.widget<Switch>(toggle).inactiveThumbColor,
        const Color(0xFFCC4422),
      );
      expect(
        tester.widget<Switch>(toggle).activeThumbColor,
        const Color(0xFF22CC44),
      );
      expect(model.sent, isEmpty);
      await show(true);
      expect(tester.widget<Switch>(toggle).value, isFalse);

      final confirmation = Completer<void>();
      model.confirmation = confirmation;
      await tester.tap(toggle);
      await tester.pump();
      expect(model.sent.single.input, 'input');
      expect(model.sent.single.payload, 'true');
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(tester.widget<Switch>(toggle).onChanged, isNull);

      confirmation.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isTrue);
      expect(find.text('Turn on'), findsOneWidget);
      final tile = find.byType(DashboardControlTile);
      final flash = find.descendant(
        of: tile,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.liveRegion == true,
        ),
      );
      expect(flash, findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(flash, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a colored button sends one command and shows its error', (
    tester,
  ) async {
    final model = _ControlsModel()..failedInput = 'input';
    addTearDown(model.dispose);
    await _showTile(
      tester,
      model,
      const DashboardControl(
        unitIoUuid: 'input',
        mode: 'buttons',
        buttons: [
          DashboardControlButton(label: 'Run', payload: '0', color: '#112233'),
        ],
      ),
    );
    final button = find.widgetWithText(OutlinedButton, 'Run');
    final style = tester.widget<OutlinedButton>(button).style!;
    expect(style.backgroundColor!.resolve({}), const Color(0xFF112233));
    expect(style.foregroundColor!.resolve({}), Colors.white);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(model.sent.single, (input: 'input', payload: '0'));
    expect(find.byType(CatalogError), findsOneWidget);
  });

  testWidgets('numeric preview adjusts in steps without publishing', (
    tester,
  ) async {
    final model = _ControlsModel();
    addTearDown(model.dispose);
    await _showTile(
      tester,
      model,
      const DashboardControl(
        unitIoUuid: 'input',
        mode: 'number',
        number: DashboardControlNumber(
          minimum: 10,
          maximum: 30,
          step: .5,
          initial: 20,
        ),
        buttons: [],
      ),
      preview: true,
    );
    await tester.tap(find.byTooltip('Increase'));
    await tester.pumpAndSettle();
    expect(find.text('20.5'), findsOneWidget);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(model.sent, isEmpty);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a raw message can be undone and redone before sending', (
    tester,
  ) async {
    final model = _ControlsModel();
    addTearDown(model.dispose);
    await _showTile(
      tester,
      model,
      const DashboardControl(
        unitIoUuid: 'input',
        mode: 'message',
        messageCodec: 'raw',
        buttons: [],
      ),
    );
    final editor = find.byType(TextField);
    final controller = tester.widget<TextField>(editor).controller!;
    await tester.tap(editor);
    await tester.pump();
    await tester.enterText(editor, '0x 00 ff');
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(controller.text, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyY);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, '0x 00 ff');

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(model.sent.single.payload, 'AP8=');
    await tester.pump(const Duration(seconds: 1));
  }, variant: const TargetPlatformVariant({TargetPlatform.linux}));

  testWidgets('a compact number tile publishes only when Send is pressed', (
    tester,
  ) async {
    final model = _ControlsModel();
    addTearDown(model.dispose);
    await _showTile(
      tester,
      model,
      const DashboardControl(
        unitIoUuid: 'input',
        mode: 'number',
        buttons: [],
        number: DashboardControlNumber(
          minimum: 0,
          maximum: 10,
          step: 1,
          initial: 3,
          integer: true,
        ),
      ),
      size: const Size(230, 85),
    );
    await tester.tap(find.byTooltip('Increase').hitTestable());
    await tester.pump();
    expect(find.text('4'), findsOneWidget);
    expect(model.sent, isEmpty);
    await tester.tap(find.text('Send').hitTestable());
    await tester.pumpAndSettle();
    expect(model.sent.single.payload, '4');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a group fills a wide row and keeps three commands reachable', (
    tester,
  ) async {
    final model = _ControlsModel();
    addTearDown(model.dispose);
    const control = DashboardControl(
      unitIoUuid: 'input',
      mode: 'buttons',
      buttons: [
        DashboardControlButton(label: 'Reset', payload: '0'),
        DashboardControlButton(label: 'Set 3', payload: '3'),
        DashboardControlButton(label: 'Set 8', payload: '8'),
      ],
    );
    await _showTile(tester, model, control, size: const Size(640, 100));
    final first = tester.getRect(find.widgetWithText(OutlinedButton, 'Reset'));
    final last = tester.getRect(find.widgetWithText(OutlinedButton, 'Set 8'));
    final tile = tester.getRect(find.byType(DashboardControlTile));
    expect(last.top, first.top);
    expect(tile.right - last.right, closeTo(first.left - tile.left, .01));

    await _showTile(tester, model, control, size: const Size(185, 85));
    for (final label in ['Reset', 'Set 3', 'Set 8']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('Set 8').hitTestable());
    await tester.pumpAndSettle();
    expect(model.sent.single.payload, '8');
    await tester.pump(const Duration(seconds: 1));
  });
}

Future<void> _showTile(
  WidgetTester tester,
  _ControlsModel model,
  DashboardControl control, {
  String language = 'en',
  bool preview = false,
  Size? size,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: size?.width ?? double.infinity,
        height: size?.height ?? double.infinity,
        child: DashboardControlTile(
          model: model,
          language: language,
          control: control,
          tileUuid: 'test',
          preview: preview,
        ),
      ),
    ),
  ),
);

class _ControlsModel extends AppModel {
  _ControlsModel({List<UnitIo>? inputs})
    : inputs = inputs ?? [input('control', uuid: 'input')],
      super(store: MemoryVaultStore()) {
    vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 'token',
        userUuid: 'owner',
        role: 'User',
        active: true,
      ),
    );
  }

  static const _unit = Unit(
    uuid: 'unit',
    iconUuid: '',
    visibility: 'Private',
    name: 'Demo device',
    created: '',
    auto: false,
    branch: '',
    updated: '',
    creatorUuid: 'owner',
    repoUuid: 'repo',
  );

  static UnitIo input(String topic, {required String uuid}) => UnitIo(
    uuid: uuid,
    type: 'Input',
    visibility: 'Private',
    rewritable: true,
    topic: topic,
    updated: '',
    pipeActive: false,
    created: '',
    unitUuid: _unit.uuid,
    creatorUuid: _unit.creatorUuid,
  );

  final List<UnitIo> inputs;
  final sent = <({String input, String payload})>[];
  final validated = <String>[];
  final schemaReads = <String>[];
  final firmwareRequests = <String>[];
  Completer<void>? confirmation;
  String? failedInput;
  UnitIoSchema schema = _variantSchema;

  @override
  Future<({int count, List<Unit> units})> listUnits({
    required int offset,
    required int limit,
    UnitQuery? query,
    String? creatorUuid,
    String? inputUuid,
    bool includeIos = false,
    List<String>? ioTypes,
  }) async => (count: 1, units: const [_unit]);

  @override
  Future<Unit> readUnit(String uuid) async => _unit;

  @override
  Future<({int count, List<UnitIo> ios})> searchIos({
    required int offset,
    required int limit,
    required String search,
    String? unitUuid,
    List<String>? types,
  }) async => (count: inputs.length, ios: inputs);

  @override
  Future<UnitIo> readUnitIo(String uuid) async =>
      inputs.singleWhere((input) => input.uuid == uuid);

  @override
  Future<UnitIoSchema?> readUnitIoSchema(String uuid) async {
    schemaReads.add(uuid);
    return schema;
  }

  @override
  Future<void> publishUnitIoMessage(String uuid, String payload) async {
    sent.add((input: uuid, payload: payload));
  }

  @override
  Future<void> validateDashboardControlPayload(
    String unitIoUuid,
    String payload,
  ) async {
    expect(unitIoUuid, 'input');
    validated.add(payload);
  }

  @override
  Future<void> fireDashboardControl(
    String scope,
    String tileUuid,
    String action,
    String input,
    String payload,
  ) async {
    expect(scope, controlScope);
    sent.add((input: input, payload: payload));
    if (input == failedInput) throw StateError('Rejected input');
    await confirmation?.future;
  }

  @override
  Future<void> fireDashboardFirmwareUpdate(
    String scope,
    String tileUuid,
    String input,
  ) async {
    expect(scope, controlScope);
    firmwareRequests.add(input);
  }
}
