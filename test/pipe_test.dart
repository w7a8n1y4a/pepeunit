import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show FontLoader, LogicalKeyboardKey, SystemChannels, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/code/code_highlight.dart';
import 'package:pepeunit_client/features/code/code_modal.dart';
import 'package:pepeunit_client/features/code/code_view.dart' show CodeView;
import 'package:pepeunit_client/features/units/unit_pipe_pages.dart';
import 'package:pepeunit_client/features/units/unit_io_list_page.dart';
import 'package:pepeunit_client/features/units/unit_io_page.dart';
import 'package:pepeunit_client/features/workspace/app_shell.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_switch.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/units/pipe.dart';
import 'package:pepeunit_client/units/unit.dart';

import 'support/local_account.dart';

void main() {
  group('highlight', () {
    String joined(List<CodeToken> line) => line.map((t) => t.text).join();

    List<CodeKind> kinds(List<CodeToken> line) => [
      for (final token in line) token.kind,
    ];

    test('json keeps every character and colors the parts', () {
      const text = '{\n    "a": [1, -2.5e3, true, null, "x"],\n    "b": {}\n}';
      final lines = codeTokens(text, CodeLanguage.json);
      expect([for (final line in lines) joined(line)].join('\n'), text);
      final second = lines[1];
      expect(second.firstWhere((t) => t.text == '"a"').kind, CodeKind.key);
      expect(second.firstWhere((t) => t.text == '"x"').kind, CodeKind.string);
      expect(second.firstWhere((t) => t.text == '1').kind, CodeKind.number);
      expect(
        second.firstWhere((t) => t.text == '-2.5e3').kind,
        CodeKind.number,
      );
      expect(second.firstWhere((t) => t.text == 'true').kind, CodeKind.keyword);
      expect(second.firstWhere((t) => t.text == 'null').kind, CodeKind.keyword);
    });

    test('auto colors json only', () {
      expect(codeSniff('  {"a": 1}'), CodeLanguage.json);
      expect(codeSniff('[1]'), CodeLanguage.json);
      expect(codeSniff('23.5'), CodeLanguage.plain);
      final plain = codeTokens('hello: world', CodeLanguage.auto);
      expect(kinds(plain.single), [CodeKind.plain]);
    });

    test('yaml keeps every character and colors the parts', () {
      const text = '''# pipe
active_period:
  type: Permanent
filters:
  max_rate: 5
  last_unique_check: false
  filtering_values: [1, "two", 3.5]
  note: "a: b" # tail
processing_policy:
  policy_type: NRecords
list:
  - one
  - key: |
      free: text
      more
  - end
''';
      final lines = codeTokens(text, CodeLanguage.yaml);
      expect([for (final line in lines) joined(line)].join('\n'), text);
      expect(kinds(lines[0]), [CodeKind.comment]);
      expect(lines[1].first.kind, CodeKind.key);
      expect(lines[2].firstWhere((t) => t.text == 'type').kind, CodeKind.key);
      expect(
        lines[2].firstWhere((t) => t.text == 'Permanent').kind,
        CodeKind.string,
      );
      expect(lines[4].firstWhere((t) => t.text == '5').kind, CodeKind.number);
      expect(
        lines[5].firstWhere((t) => t.text == 'false').kind,
        CodeKind.keyword,
      );
      expect(
        lines[6].firstWhere((t) => t.text == '"two"').kind,
        CodeKind.string,
      );
      expect(
        lines[7].firstWhere((t) => t.text == '"a: b"').kind,
        CodeKind.string,
      );
      expect(lines[7].last.kind, CodeKind.comment);
      expect(lines[11].first.kind, CodeKind.plain);
      expect(lines[11].firstWhere((t) => t.text == '-').kind, CodeKind.punct);
      // Lines inside a block scalar are text, even with a colon in them.
      expect(kinds(lines[13]), [CodeKind.string]);
      expect(kinds(lines[14]), [CodeKind.string]);
      expect(
        lines[15].firstWhere((t) => t.text == 'end').kind,
        CodeKind.string,
      );
      expect(lines[15].firstWhere((t) => t.text == '-').kind, CodeKind.punct);
    });

    test('a field controller keeps the text it shows', () {
      final controller = CodeController(language: CodeLanguage.yaml)
        ..text = 'a: 1\nb: "x"';
      addTearDown(controller.dispose);
      final span = codeSpans(
        controller.text,
        CodeLanguage.yaml,
        const TextStyle(),
      );
      expect(TextSpan(children: span).toPlainText(), controller.text);
    });
  });

  group('pipe config', () {
    test('the stored policy and its label', () {
      expect(pipePolicyOfStored(null), isNull);
      expect(pipePolicyOfStored(''), isNull);
      expect(pipePolicyOfStored('not json'), isNull);
      expect(
        pipePolicyOfStored(
          '{"processing_policy": {"policy_type": "NRecords"}}',
        ),
        'NRecords',
      );
      expect(
        pipePolicyOfStored('{"processing_policy": {"policy_type": "Other"}}'),
        isNull,
      );
      expect(pipePolicyOfYaml(pipeConfigTemplate), 'LastValue');
      expect(pipePolicyOfYaml('a: ['), isNull);
      expect(pipePolicyLabel('ru', 'TimeWindow'), 'Временное окно');
      expect(pipePolicyLabel('en', 'TimeWindow'), 'Time window');
      expect(pipePolicyLabel('ru', 'Aggregation'), 'Агрегация');
    });

    test('syntax is told before the backend is asked', () {
      expect(pipeSyntaxIssue(pipeConfigTemplate), isNull);
      expect(pipeSyntaxIssue('')!.kind, PipeSyntaxKind.empty);
      expect(pipeSyntaxIssue('- a\n- b')!.kind, PipeSyntaxKind.notMap);
      final broken = pipeSyntaxIssue('a: 1\nb: [1, 2\nc: 3');
      expect(broken!.kind, PipeSyntaxKind.yaml);
      expect(broken.line, greaterThan(1));
      expect(pipeSyntaxText('ru', broken), startsWith('YAML, строка'));
    });

    test('a topic makes a file name', () {
      expect(pipeFileStem('abc/pepeunit', 'x'), 'abc_pepeunit');
      expect(pipeFileStem('///', 'x'), 'x');
    });
  });

  group('screen', () {
    Future<(AppModel, _PipeApi, MemoryKeyFilePort)> open(
      WidgetTester tester,
      _PipeApi api, {
      Size size = const Size(1000, 800),
      bool shell = false,
      bool embedded = false,
      bool topicList = false,
      bool appTypography = false,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      if (appTypography) {
        final font = FontLoader('OpenGost Type B')
          ..addFont(rootBundle.load('assets/fonts/OpenGostTypeB-Regular.ttf'));
        await font.load();
      }
      final files = MemoryKeyFilePort();
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        files: files,
      );
      await model.load();
      useLocalAccount(model.vault);
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          role: 'User',
          userUuid: 'me',
          active: true,
        ),
      );
      final exit = PipeEditorExit();
      final editor = GoRoute(
        path: 'editor',
        onExit: (_, state) => exit.confirmRoute(state.pageKey),
        builder: (_, state) => UnitPipeEditorPage(
          uuid: state.pathParameters['io']!,
          exit: exit,
          routeKey: state.pageKey,
        ),
      );
      final pipe = GoRoute(
        path: embedded ? 'pipe' : '/units/:uuid/io/:io/pipe',
        builder: (_, state) => UnitPipePage(uuid: state.pathParameters['io']!),
        routes: [editor],
      );
      final router = GoRouter(
        initialLocation: topicList
            ? '/units/u1/io'
            : embedded
            ? '/units/u1/io/io1'
            : '/units/u1/io/io1/pipe',
        routes: [
          if (topicList)
            GoRoute(
              path: '/units/:uuid/io',
              builder: (_, state) =>
                  UnitIoListPage(uuid: state.pathParameters['uuid']!, scope: 5),
            ),
          if (embedded)
            GoRoute(
              path: '/units/:uuid/io/:io',
              onExit: (_, state) => exit.confirmRoute(state.pageKey),
              builder: (_, state) => UnitIoPage(
                unitUuid: state.pathParameters['uuid']!,
                uuid: state.pathParameters['io']!,
                openPipe: state.uri.queryParameters['view'] == 'pipe',
                editorExit: exit,
                editorRouteKey: state.pageKey,
              ),
              routes: [pipe],
            )
          else
            pipe,
          GoRoute(
            path: '/units/pipe/:uuid/data',
            builder: (_, state) => UnitPipeDataPage(
              uuid: state.pathParameters['uuid']!,
              scope: 5,
              initialType: state.uri.queryParameters['type'],
            ),
          ),
          GoRoute(
            path: '/destination',
            builder: (_, _) => const Text('Destination'),
          ),
          GoRoute(
            path: '/peers/instance',
            builder: (_, _) => const Text('Favorite instance'),
          ),
          GoRoute(path: '/', builder: (_, _) => const Text('Home')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp.router(
            routerConfig: router,
            theme: appTypography
                ? ThemeData(fontFamily: 'OpenGost Type B')
                : null,
            builder: shell
                ? (_, child) => WorkspaceShell(
                    router: router,
                    replaceSearch: () => exit.isOpen,
                    child: child!,
                  )
                : null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (model, api, files);
    }

    Finder button(String hint) => find.byWidgetPredicate(
      (widget) => widget is CatalogButton && widget.hint == 'node-pipe-$hint',
    );

    CatalogButton action(WidgetTester tester, String hint) =>
        tester.widget<CatalogButton>(button(hint));

    Finder toolbarAction(String hint) => find.byWidgetPredicate(
      (widget) => widget is CatalogButton && widget.hint == 'button-pipe-$hint',
    );

    void expectEditorToolbar(WidgetTester tester) {
      final file = tester.getCenter(toolbarAction('file'));
      final check = tester.getCenter(toolbarAction('check'));
      final save = tester.getCenter(toolbarAction('save'));
      expect(file.dy, closeTo(check.dy, 0.1));
      expect(check.dy, closeTo(save.dy, 0.1));
      expect(file.dx, lessThan(check.dx));
      expect(check.dx, lessThan(save.dx));
    }

    const actions = ['editor', 'data', 'import', 'export', 'clear'];
    final processing = find.widgetWithText(
      WorkspaceSwitch,
      'Обработка DataPipe',
    );

    testWidgets('disabled processing leaves actions unavailable', (
      tester,
    ) async {
      final (_, api, _) = await open(tester, _PipeApi());
      final flag = tester.widget<WorkspaceSwitch>(processing);
      expect(flag.value, isFalse);
      expect(flag.onChanged, isNotNull);
      for (final id in actions) {
        expect(action(tester, id).onPressed, isNull, reason: id);
      }
      expect(action(tester, 'clear').danger, isTrue);
      expect(action(tester, 'clear').primary, isTrue);
      expect(api.calls, isEmpty);
    });

    testWidgets('the switch enables processing and its actions', (
      tester,
    ) async {
      final (_, api, _) = await open(tester, _PipeApi());
      await tester.tap(processing);
      await tester.pumpAndSettle();
      expect(api.patch, {'is_data_pipe_active': true});
      expect(tester.widget<WorkspaceSwitch>(processing).value, isTrue);
      for (final id in actions) {
        expect(action(tester, id).onPressed, isNotNull, reason: id);
      }
    });

    testWidgets('a valid config shows its storage policy', (tester) async {
      await open(
        tester,
        _PipeApi(
          active: true,
          yml: '{"processing_policy": {"policy_type": "TimeWindow"}}',
        ),
      );
      expect(find.text('Временное окно'), findsOneWidget);
      expect(button('import'), findsOneWidget);
      expect(button('export'), findsOneWidget);
    });

    testWidgets('the topic list opens DataPipe directly for an owned I/O', (
      tester,
    ) async {
      final (model, _, _) = await open(
        tester,
        _PipeApi(active: true),
        embedded: true,
        topicList: true,
        size: const Size(390, 844),
      );
      final shortcut = find.byWidgetPredicate(
        (widget) => widget is CatalogButton && widget.hint == 'topic-datapipe',
      );
      expect(find.byKey(const ValueKey('io:io1')), findsOneWidget);
      expect(find.byKey(const ValueKey('io:io2')), findsOneWidget);
      expect(shortcut, findsOneWidget);
      expect(tester.widget<CatalogButton>(shortcut).selected, isTrue);
      final router = GoRouter.of(tester.element(find.byType(UnitIoListPage)));

      await tester.tap(shortcut);
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), '/units/u1/io/io1?view=pipe');
      expect(find.byType(UnitIoPage), findsOneWidget);
      expect(processing, findsOneWidget);
      expect(find.byType(UnitPipeEditorPage), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      model.portraits[devInstanceUrl] = const InstancePortrait(
        url: devInstanceUrl,
        datapipe: false,
      );
      model.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byType(UnitIoListPage), findsOneWidget);
      expect(shortcut, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('LastValue has no upload and no download', (tester) async {
      await open(
        tester,
        _PipeApi(
          active: true,
          yml: '{"processing_policy": {"policy_type": "LastValue"}}',
        ),
      );
      expect(button('import'), findsNothing);
      expect(button('export'), findsNothing);
      for (final id in ['editor', 'data', 'clear']) {
        expect(action(tester, id).onPressed, isNotNull, reason: id);
      }
      expect(find.text('Последнее значение'), findsOneWidget);
    });

    testWidgets('a phone opens the YAML editor inside the topic', (
      tester,
    ) async {
      final (_, api, _) = await open(
        tester,
        _PipeApi(active: true),
        embedded: true,
        size: const Size(390, 844),
        appTypography: true,
      );
      final topic = find.text('u/pepeunit');
      expect(topic, findsOneWidget);
      expect(find.text('Последнее значение'), findsOneWidget);
      final menu = find.byKey(const ValueKey('topic-section-select'));
      Future<void> section(String label) async {
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(MenuItemButton, label));
        await tester.pumpAndSettle();
      }

      await section('Настройки');
      expect(find.text('Разрешить перезапись входа'), findsOneWidget);
      await section('DataPipe');
      expect(menu, findsOneWidget);
      expect(processing, findsOneWidget);
      expect(button('editor'), findsNothing);
      expect(find.text('Редактор DataPipe'), findsOneWidget);
      expect(find.text('Проверить'), findsOneWidget);
      expectEditorToolbar(tester);
      const draft = 'filters: {}\n';
      final editor = find.descendant(
        of: find.byType(UnitPipeEditorPage),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(editor);
      final checks = api.calls.where((call) => call == 'check').length;
      await tester.enterText(editor, draft);
      await tester.pump(const Duration(milliseconds: 800));
      expect(api.calls.where((call) => call == 'check'), hasLength(checks));
      final save = find.text('Сохранить');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(api.set, draft);
      expect(find.text('Сохранено'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'suggestions remain visible and tappable near the phone screen edge',
      (tester) async {
        await (FontLoader('JetBrains Mono')..addFont(
              rootBundle.load('assets/fonts/JetBrainsMono-Regular.ttf'),
            ))
            .load();
        await open(
          tester,
          _PipeApi(active: true),
          size: const Size(360, 780),
          appTypography: true,
          embedded: true,
          shell: true,
        );
        await tester.tap(find.byKey(const ValueKey('topic-section-select')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(MenuItemButton, 'DataPipe'));
        await tester.pumpAndSettle();
        final field = find.byType(TextField).last;
        final draft = pipeConfigTemplate.replaceFirst('LastValue', 'NRecords');
        await tester.enterText(field, '$draft  n');
        await tester.pumpAndSettle();
        final menu = find.byKey(const ValueKey('pipe-completions'));
        expect(tester.getBottomLeft(menu).dy, lessThanOrEqualTo(780));
        await tester.tap(
          find.byKey(const ValueKey('pipe-complete-n_records_count')),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(field).controller!.text,
          endsWith('  n_records_count: '),
        );
      },
    );

    testWidgets('a long topic contract scrolls inside its overview card', (
      tester,
    ) async {
      final lines = [
        for (var index = 0; index < 80; index++) 'field$index: int',
      ];
      final shortValue = lines.take(20).join('\n');
      await open(
        tester,
        _PipeApi(
          state: shortValue,
          schema: UnitIoSchema(
            yaml: lines.join('\n'),
            valueTypeYaml: lines.join('\n'),
            valueType: 'int',
          ),
        ),
        embedded: true,
        size: const Size(1200, 1000),
      );
      final code = find.byType(CodeView);
      expect(code, findsNWidgets(2));
      expect(tester.getTopLeft(code.first).dx, tester.getTopLeft(code.last).dx);
      expect(
        tester.getTopLeft(code.first).dy,
        lessThan(tester.getTopLeft(code.last).dy),
      );
      final contract = tester.state<ScrollableState>(
        find.descendant(of: code.last, matching: find.byType(Scrollable)),
      );
      expect(
        tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .where(
              (region) =>
                  region.position.axisDirection == AxisDirection.down &&
                  region.position.maxScrollExtent > 0.01,
            ),
        [contract],
      );

      await tester.tap(find.text('Значение'));
      await tester.pumpAndSettle();
      expect(code, findsOneWidget);
      final valueLayout = tester.widget<CodeView>(code).layout;
      expect(tester.getSize(code).height, closeTo(valueLayout.total, 1));
      expect(tester.getSize(find.byType(CodeModal)).height, lessThan(580));

      await tester.tap(find.text('Типизация'));
      await tester.pumpAndSettle();
      expect(tester.getSize(code).height, greaterThan(500));
      final type = tester.state<ScrollableState>(
        find.descendant(of: code, matching: find.byType(Scrollable)),
      );
      expect(type.position.maxScrollExtent, greaterThan(0));
      type.position.jumpTo(type.position.maxScrollExtent);
      await tester.pump();
      expect(find.text('field79: int'), findsOneWidget);

      await tester.tap(find.text('Отправка'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(TextField)).height, lessThan(160));
      expect(find.text('Отправить'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a short topic viewport keeps both overview cards reachable', (
      tester,
    ) async {
      await open(
        tester,
        _PipeApi(
          state: '{"ready": true}',
          schema: const UnitIoSchema(
            yaml: 'ready:\n  type: boolean',
            valueTypeYaml: 'type: boolean',
          ),
        ),
        embedded: true,
        size: const Size(390, 320),
      );
      final contract = find.text('Контракт топика');
      await tester.ensureVisible(contract);
      await tester.pumpAndSettle();
      expect(contract.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'the embedded editor protects drafts when leaving or disabling',
      (tester) async {
        final (_, api, _) = await open(
          tester,
          _PipeApi(active: true),
          embedded: true,
          appTypography: true,
        );
        await tester.tap(find.text('DataPipe').first);
        await tester.pumpAndSettle();
        expectEditorToolbar(tester);
        final editor = find.descendant(
          of: find.byType(UnitPipeEditorPage),
          matching: find.byType(TextField),
        );
        const draft = 'filters: {}\n';
        await tester.enterText(editor, draft);
        final overview = find.text('Обзор');
        await tester.ensureVisible(overview);
        await tester.tap(overview);
        await tester.pumpAndSettle();
        expect(find.text('Есть несохранённые изменения.'), findsOneWidget);
        await tester.tap(find.text('Продолжить правки'));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(editor).controller!.text, draft);

        final router = GoRouter.of(
          tester.element(find.byType(UnitPipeEditorPage)),
        );
        router.go('/destination');
        await tester.pumpAndSettle();
        expect(find.text('Destination'), findsNothing);
        await tester.tap(find.text('Продолжить правки'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(processing);
        await tester.tap(processing);
        await tester.pumpAndSettle();
        expect(find.text('Есть несохранённые изменения.'), findsOneWidget);
        expect(api.active, isTrue);
        await tester.tap(find.text('Выйти без сохранения'));
        await tester.pumpAndSettle();
        expect(api.active, isFalse);
        expect(editor, findsNothing);
        expect(action(tester, 'data').onPressed, isNull);
      },
    );

    testWidgets('the editor opens with the stored config and checks it', (
      tester,
    ) async {
      final (_, api, _) = await open(
        tester,
        _PipeApi(
          active: true,
          yml: '{"processing_policy": {"policy_type": "LastValue"}}',
          config: 'processing_policy:\n  policy_type: LastValue\n',
        ),
        appTypography: true,
      );
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      expect(find.text('Редактор DataPipe'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, contains('policy_type: LastValue'));
      expect(api.calls, contains('check'));
      expect(find.text('Сохранить'), findsOneWidget);
      expect(find.text('Проверить'), findsOneWidget);
      expectEditorToolbar(tester);
      expect(find.text('Загрузить'), findsNothing);
      await tester.tap(find.text('Файл YAML'));
      await tester.pumpAndSettle();
      expect(find.text('Копировать'), findsOneWidget);
      expect(find.text('Загрузить'), findsOneWidget);
      expect(find.text('Выгрузить'), findsOneWidget);
      await tester.tap(find.text('Выгрузить'));
      await tester.pumpAndSettle();
      expect(find.text('Допустимые параметры'), findsNothing);
      expect(find.text('Параметры DataPipe'), findsNothing);
      expect(find.text('Документация'), findsOneWidget);
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.text('Скопировать пример'));
      await tester.pumpAndSettle();
      for (final example in pipeExamples.keys) {
        expect(find.text(example), findsOneWidget);
      }
      await tester.tap(find.text('NRecords'));
      await tester.pumpAndSettle();
      expect(find.text('Пример NRecords скопирован'), findsOneWidget);
      expect(clipboard, pipeExamples['NRecords']);
      expect(field.controller!.text, contains('policy_type: LastValue'));
      expect(api.calls.where((c) => c == 'options:io1'), hasLength(1));
    });

    testWidgets('stored data uses the catalog and opens the complete value', (
      tester,
    ) async {
      final (model, api, _) = await open(
        tester,
        _PipeApi(
          active: true,
          yml: '{"processing_policy": {"policy_type": "NRecords"}}',
        ),
      );
      final limit = model.cappedLimit(catalogPageSize);
      await tester.tap(button('data'));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogGrid), findsOneWidget);
      expect(api.calls, contains('samples:NRecords:0:$limit'));

      await tester.tap(find.byType(CatalogCard));
      await tester.pumpAndSettle();
      final view = tester.widget<CodeModal>(find.byType(CodeModal));
      expect(view.text, '{\n    "reading": 21.5\n}');
      view.onClose!();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Следующие'));
      await tester.pumpAndSettle();
      expect(api.calls, contains('samples:NRecords:$limit:$limit'));
      await tester.tap(find.text('Фильтры'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Временное окно'));
      await tester.pumpAndSettle();
      expect(api.calls, contains('samples:TimeWindow:0:$limit'));
    });

    testWidgets('the phone editor keeps the YAML and help on one route', (
      tester,
    ) async {
      await open(
        tester,
        _PipeApi(active: true),
        size: const Size(320, 780),
        appTypography: true,
      );
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expectEditorToolbar(tester);
      final file = toolbarAction('file');
      expect(tester.widget<CatalogButton>(file).iconOnly, isTrue);
      expect(find.byTooltip('Файл YAML'), findsOneWidget);
      expect(find.byTooltip('Проверить'), findsOneWidget);
      expect(find.byTooltip('Сохранить'), findsOneWidget);
      expect(
        tester.getCenter(file).dy,
        tester.getCenter(find.byKey(const ValueKey('workspace-back'))).dy,
      );
      await tester.tap(file);
      await tester.pumpAndSettle();
      expect(find.text('Загрузить'), findsOneWidget);
      await tester.tap(file);
      await tester.pumpAndSettle();
      expect(find.text('Этапы DataPipe'), findsNothing);
      expect(find.byTooltip('Документация'), findsOneWidget);
      expect(find.byTooltip('Подсказки · Ctrl+Space'), findsOneWidget);
      final field = find.byType(TextField);
      await tester.enterText(field, 'filters: {}\n');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Назад'));
      await tester.pumpAndSettle();
      expect(find.text('Есть несохранённые изменения.'), findsOneWidget);
      await tester.tap(find.text('Продолжить правки'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'filters: {}\n');
    });

    for (final platformHistory in [false, true]) {
      testWidgets(
        'the dirty editor guards ${platformHistory ? 'browser history' : 'workspace navigation'}',
        (tester) async {
          await open(tester, _PipeApi(active: true));
          await tester.tap(find.text('Редактор'));
          await tester.pumpAndSettle();
          final router = GoRouter.of(
            tester.element(find.byType(UnitPipeEditorPage)),
          );
          final field = find.byType(TextField);
          const draft = 'filters: {}\n';
          await tester.enterText(field, draft);
          await tester.pumpAndSettle();

          Future<void> leave() async {
            if (platformHistory) {
              await router.routeInformationProvider.didPushRouteInformation(
                RouteInformation(uri: Uri.parse('/destination')),
              );
            } else {
              router.go('/destination');
            }
            await tester.pumpAndSettle();
          }

          await leave();
          expect(find.text('Есть несохранённые изменения.'), findsOneWidget);
          expect(find.text('Destination'), findsNothing);
          await tester.tap(find.text('Продолжить правки'));
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(field).controller!.text, draft);

          await leave();
          await tester.tap(find.text('Выйти без сохранения'));
          await tester.pumpAndSettle();
          expect(find.text('Destination'), findsOneWidget);
        },
      );
    }

    testWidgets('workspace navigation waits for a save in flight', (
      tester,
    ) async {
      final save = Completer<void>();
      final api = _PipeApi(active: true, saveBarrier: save.future);
      await open(tester, api);
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      final router = GoRouter.of(
        tester.element(find.byType(UnitPipeEditorPage)),
      );
      const draft = 'filters: {}\n';
      await tester.enterText(find.byType(TextField), draft);
      await tester.pump();
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      expect(api.set, draft);

      router.go('/destination');
      await tester.pump();
      await tester.pump();
      expect(find.text('Destination'), findsNothing);
      expect(find.text('Дождитесь сохранения YAML.'), findsOneWidget);
      expect(find.text('Выйти без сохранения'), findsNothing);

      save.complete();
      await tester.pumpAndSettle();
      expect(find.text('Destination'), findsOneWidget);
    });

    testWidgets('opening the favorite from a phone protects a DataPipe draft', (
      tester,
    ) async {
      final (model, _, _) = await open(
        tester,
        _PipeApi(active: true),
        size: const Size(390, 780),
        shell: true,
      );
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      const draft = 'filters: {}\n';
      await tester.enterText(field, draft);
      await tester.pumpAndSettle();

      Future<void> openFavorite() async {
        await tester.tap(find.byKey(const ValueKey('shell-instance')));
        await tester.pumpAndSettle();
      }

      await openFavorite();
      expect(model.target?.url, devInstanceUrl);
      expect(find.text('Есть несохранённые изменения.'), findsOneWidget);
      await tester.tap(find.text('Продолжить правки'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, draft);

      await openFavorite();
      await tester.tap(find.text('Выйти без сохранения'));
      await tester.pumpAndSettle();
      expect(model.target?.url, devInstanceUrl);
      expect(find.text('Favorite instance'), findsOneWidget);
    });

    testWidgets(
      'checks a settled draft once and ignores an older server reply',
      (tester) async {
        final api = _PipeApi(active: true);
        await open(tester, api);
        await tester.tap(find.text('Редактор'));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final checks = api.calls.where((name) => name == 'check');
        expect(checks, hasLength(1));
        final slow = Completer<List<PipeIssue>>();
        api.nextCheck = slow.future;
        String draft(int rate) =>
            pipeConfigTemplate.replaceFirst('max_rate: 5', 'max_rate: $rate');
        await tester.enterText(field, draft(7));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.enterText(field, draft(8));
        await tester.pump(const Duration(milliseconds: 400));
        expect(checks, hasLength(1));
        await tester.pump(const Duration(milliseconds: 300));
        expect(checks, hasLength(2));
        await tester.enterText(field, draft(9));
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump();
        expect(checks, hasLength(3));
        slow.complete([
          const PipeIssue(stage: 'Filters', message: 'obsolete', code: 1),
        ]);
        await tester.pumpAndSettle();
        expect(find.textContaining('obsolete'), findsNothing);
        expect(find.text('Проверка пройдена'), findsOneWidget);
        expect(api.set, isNull);
        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();
        expect(api.set, draft(9));
        expect(checks, hasLength(3));
      },
    );

    testWidgets(
      'required settings are marked while typing and the error jumps to the line',
      (tester) async {
        final api = _PipeApi(active: true);
        await open(tester, api);
        await tester.tap(find.text('Редактор'));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final draft = pipeConfigTemplate.replaceFirst('LastValue', 'NRecords');
        await tester.enterText(field, draft);
        await tester.pumpAndSettle();
        final issue = find.textContaining('n_records_count');
        expect(issue, findsOneWidget);
        final controller =
            tester.widget<TextField>(field).controller! as CodeController;
        final spans = controller.buildTextSpan(
          context: tester.element(field),
          withComposing: false,
        );
        expect(spans.toPlainText(), draft);
        expect(
          spans.children!.whereType<TextSpan>().any(
            (span) =>
                span.text == 'policy_type' &&
                span.style?.decorationStyle == TextDecorationStyle.wavy,
          ),
          isTrue,
        );
        await tester.ensureVisible(issue);
        await tester.tap(issue);
        await tester.pumpAndSettle();
        expect(
          controller.selection.extentOffset,
          draft.indexOf('  policy_type'),
        );
        expect(api.calls.where((name) => name == 'check'), hasLength(1));
      },
    );

    testWidgets(
      'completion follows the caret, supports keys and undo and does not change the suffix',
      (tester) async {
        await open(tester, _PipeApi(active: true));
        await tester.tap(find.text('Редактор'));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final controller = tester.widget<TextField>(field).controller!;
        const source = 'processing_policy:\n  pol\n# tail';
        await tester.showKeyboard(field);
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: source,
            selection: TextSelection.collapsed(offset: source.indexOf('\n#')),
          ),
        );
        await tester.pumpAndSettle();
        Finder item(String name) => find.byKey(ValueKey('pipe-complete-$name'));
        expect(item('policy_type'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(controller.text, 'processing_policy:\n  policy_type: \n# tail');
        expect(item('LastValue'), findsOneWidget);
        expect(item('Aggregation'), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(
          controller.text,
          'processing_policy:\n  policy_type: NRecords\n# tail',
        );
        expect(
          controller.selection.extentOffset,
          controller.text.indexOf('\n#'),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(controller.text, 'processing_policy:\n  policy_type: \n# tail');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('pipe-completions')), findsNothing);
        expect(find.text('Есть несохранённые изменения.'), findsNothing);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        await tester.tap(item('TimeWindow'));
        await tester.pumpAndSettle();
        expect(
          controller.text,
          'processing_policy:\n  policy_type: TimeWindow\n# tail',
        );
      },
    );

    testWidgets('on a phone, suggestions can be opened and accepted by touch', (
      tester,
    ) async {
      await open(
        tester,
        _PipeApi(active: true),
        size: const Size(320, 780),
        appTypography: true,
      );
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      final controller = tester.widget<TextField>(field).controller!;
      await tester.enterText(field, 'filters:\n  ty');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Подсказки · Ctrl+Space'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('pipe-complete-type_input_value')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pipe-complete-Number')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pipe-complete-Text')));
      await tester.pumpAndSettle();
      expect(controller.text, 'filters:\n  type_input_value: Text');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a broken text shows its error under the editor', (
      tester,
    ) async {
      final (_, api, _) = await open(
        tester,
        _PipeApi(active: true, config: 'a: 1\n'),
      );
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'a: [1\nb: 2');
      await tester.pump();
      expect(find.textContaining('YAML, строка'), findsOneWidget);
      final before = api.calls.where((call) => call == 'check').length;
      final check = find.text('Проверить');
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(find.textContaining('YAML, строка'), findsOneWidget);
      expect(
        api.calls.where((call) => call == 'check').length,
        before,
        reason: 'broken yaml never reaches the backend',
      );
    });

    testWidgets('the backend verdict stands under the editor and blocks save', (
      tester,
    ) async {
      final (_, api, _) = await open(
        tester,
        _PipeApi(
          active: true,
          config: 'a: 1\n',
          issues: const [
            PipeIssue(
              stage: 'Filters',
              message: 'max_rate is required',
              code: 1,
            ),
          ],
        ),
      );
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      expect(find.text('filters: max_rate is required'), findsOneWidget);
      await tester.tap(find.text('Сохранить'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(api.calls, isNot(contains('set')));
    });

    testWidgets('save sends the text typed', (tester) async {
      final (_, api, _) = await open(
        tester,
        _PipeApi(active: true, config: 'a: 1\n'),
      );
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'a: 2\n');
      await tester.pump();
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(api.set, 'a: 2\n');
      expect(find.text('Сохранено'), findsOneWidget);
    });

    testWidgets('a pipe with no config starts from the template', (
      tester,
    ) async {
      final (_, api, _) = await open(tester, _PipeApi(active: true));
      await tester.tap(find.text('Редактор'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, pipeConfigTemplate);
      expect(api.calls, isNot(contains('config')));
    });

    testWidgets('deleting the data asks once more', (tester) async {
      final (_, api, _) = await open(tester, _PipeApi(active: true));
      await tester.tap(button('clear'));
      await tester.pumpAndSettle();
      expect(api.calls, isNot(contains('delete')));
      expect(button('clear'), findsNothing);
      await tester.tap(button('confirm'));
      await tester.pumpAndSettle();
      expect(api.calls, contains('delete'));
      expect(find.text('Готово'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('back from the confirmation returns to the menu', (
      tester,
    ) async {
      final (_, api, _) = await open(tester, _PipeApi(active: true));
      await tester.tap(button('clear'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Назад'));
      await tester.pumpAndSettle();
      expect(button('clear'), findsOneWidget);
      expect(button('confirm'), findsNothing);
      expect(api.calls, isNot(contains('delete')));
    });

    testWidgets('upload sends the file, download saves the zip', (
      tester,
    ) async {
      final (_, api, files) = await open(tester, _PipeApi(active: true));
      files.nextPick = Uint8List.fromList(
        utf8.encode('state,create_datetime\n'),
      );
      await tester.tap(button('import'));
      await tester.pumpAndSettle();
      expect(api.csv, 'state,create_datetime\n');
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(button('export'));
      await tester.pumpAndSettle();
      expect(files.savedName, 'u_pepeunit.zip');
      await tester.pump(const Duration(seconds: 3));
    });
  });
}

class _PipeApi extends PepeunitApi {
  _PipeApi({
    this.active = false,
    this.yml,
    this.config,
    this.issues = const [],
    this.saveBarrier,
    this.state,
    this.schema,
  }) : super('https://devunit.pepeunit.com');

  bool active;
  final String? yml;
  final String? config;
  final List<PipeIssue> issues;
  final Future<void>? saveBarrier;
  Future<List<PipeIssue>>? nextCheck;
  final String? state;
  final UnitIoSchema? schema;
  final calls = <String>[];
  Map<String, Object?>? patch;
  String? set;
  String? csv;

  UnitIo _io({bool owned = true}) => UnitIo(
    uuid: owned ? 'io1' : 'io2',
    type: 'Input',
    visibility: owned ? 'Private' : 'Public',
    rewritable: false,
    topic: owned ? 'u/pepeunit' : 'u/shared',
    updated: '',
    pipeActive: active,
    created: '',
    unitUuid: 'u1',
    creatorUuid: owned ? 'me' : 'other',
    pipeYml: yml,
    state: state,
  );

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
  }) async => (count: 0, units: const <Unit>[]);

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
  }) async => (count: 2, ios: [_io(), _io(owned: false)]);

  @override
  Future<({int count, List<AccessGrant> grants})> accessGrants({
    required String token,
    required String resourceUuid,
    required String resourceType,
    required int offset,
    required int limit,
  }) async => (count: 0, grants: const <AccessGrant>[]);

  @override
  Future<UnitIo> readUnitIo(String token, String uuid) async => _io();

  @override
  Future<UnitIoSchema?> readUnitIoSchema(String token, String uuid) async =>
      schema;

  @override
  Future<UnitIo> updateUnitIo(
    String token,
    String uuid,
    Map<String, Object?> patch,
  ) async {
    this.patch = patch;
    active = patch['is_data_pipe_active'] == true;
    return _io();
  }

  @override
  Future<List<PipeIssue>> checkPipe(
    String token,
    Uint8List yml, {
    String? uuid,
  }) async {
    calls.add('check');
    final deferred = nextCheck;
    nextCheck = null;
    if (deferred != null) return deferred;
    return issues;
  }

  @override
  Future<Map<String, Object?>> pipeOptions(String token, String uuid) async {
    calls.add('options:$uuid');
    return {'value_type': 'string', 'modes': {}, 'time_window_sizes': []};
  }

  @override
  Future<void> setPipe(String token, String uuid, Uint8List yml) async {
    calls.add('set');
    set = utf8.decode(yml);
    await saveBarrier;
  }

  @override
  Future<Uint8List> pipeConfig(String token, String uuid) async {
    calls.add('config');
    return Uint8List.fromList(utf8.encode(config ?? ''));
  }

  @override
  Future<({int count, List<PipeRow> rows})> pipeData({
    required String token,
    required String uuid,
    required String type,
    required int offset,
    required int limit,
  }) async {
    calls.add('samples:$type:$offset:$limit');
    return (
      count: limit + 1,
      rows: const [
        PipeRow(text: '{"reading":21.5}', time: '2026-01-02T03:04:05Z'),
      ],
    );
  }

  @override
  Future<Uint8List> pipeCsv(String token, String uuid) async {
    calls.add('csv');
    return Uint8List.fromList([80, 75]);
  }

  @override
  Future<void> uploadPipeCsv(String token, String uuid, Uint8List csv) async {
    calls.add('upload');
    this.csv = utf8.decode(csv);
  }

  @override
  Future<void> deletePipeData(String token, String uuid) async {
    calls.add('delete');
  }
}
