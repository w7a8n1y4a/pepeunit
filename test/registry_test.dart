import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';
import 'package:pepeunit_client/features/registry/registry_chrome.dart';
import 'package:pepeunit_client/features/registry/registry_create_page.dart';
import 'package:pepeunit_client/features/registry/registry_creds_page.dart';
import 'package:pepeunit_client/features/registry/registry_menu_page.dart';
import 'package:pepeunit_client/features/registry/registry_page.dart';
import 'package:pepeunit_client/features/registry/repo_page.dart';
import 'package:pepeunit_client/features/slanted_choices.dart';
import 'package:pepeunit_client/features/units/unit_create_page.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/hive/hex_scene.dart' show addColor, slotLabel;
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/network_view.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/registry/registry_view.dart';
import 'package:pepeunit_client/registry/repo.dart';
import 'package:pepeunit_client/units/unit.dart';

void main() {
  test('Git links preserve the project path and encode a complete tag', () {
    final github = RegistryRepo.fromJson({
      'platform': 'Github',
      'repository_url': 'https://github.com/pepe/unit.git',
    });
    final gitlab = RegistryRepo.fromJson({
      'platform': 'Gitlab',
      'repository_url': 'https://git.example.test:8443/group/pepe/unit.git',
    });
    expect(github.gitPage.toString(), 'https://github.com/pepe/unit');
    expect(
      github.tagPage('v1', released: true).toString(),
      'https://github.com/pepe/unit/releases/tag/v1',
    );
    expect(
      github.tagPage('test/v2', released: false).toString(),
      'https://github.com/pepe/unit/tree/test%2Fv2',
    );
    expect(
      gitlab.tagPage('v1', released: true).toString(),
      'https://git.example.test:8443/group/pepe/unit/-/releases/v1',
    );
    expect(
      gitlab.tagPage('test/v2', released: false).toString(),
      'https://git.example.test:8443/group/pepe/unit/-/tags/test%2Fv2',
    );
  });

  test('repository caption keeps the end of the link', () {
    expect(
      repoCaption('https://github.com/pepe/unit.git'),
      'github.com/pepe/unit',
    );
    expect(repoCaption('HTTP://gitlab.com/a/b.git'), 'gitlab.com/a/b');
    expect(repoCaption('github.com/a/b'), 'github.com/a/b');
    const exact = '123456789012345678901234';
    expect(exact.length, 24);
    expect(repoCaption('https://$exact.git'), exact);
    expect(
      repoCaption(
        'https://github.com/pepe/pepeunit/units/universal_test_unit.git',
      ),
      'nits/universal_test_unit',
    );
    expect(repoCaption('https://x.git').length, lessThanOrEqualTo(24));
  });

  test('registry search uses url order and a public or private flag', () {
    final query = RepoQuery();
    expect(query.order, 'units');
    expect(query.publicOnly, isNull);
    expect(query.toggleKind('public'), isTrue);
    expect(query.publicOnly, isFalse);
    expect(query.toggleKind('private'), isTrue);
    expect(query.kinds, isEmpty);
    expect(query.setOrder('desc'), isTrue);
    expect(query.setOrder('desc'), isFalse);
    expect(query.setOrder('sideways'), isFalse);
    expect(headPageLimit(1), 4);
    expect(headPageLimit(searchScaleTick), 10);
    expect(headPageLimit(scaleTickMax), 16);
    expect(
      pageWindowText(offset: 0, limit: 16, count: 40, ofWord: 'из'),
      '1-16 из 40',
    );
    expect(listCanBack(offset: 0, count: 40), isFalse);
    expect(listCanForward(offset: 0, limit: 16, count: 40), isTrue);
    final board = reposBoard(
      tick: scaleTickMax,
      uuids: [for (var i = 0; i < 16; i++) 'r$i'],
    );
    expect(board.slots.firstWhere((slot) => slot.id == 'back').q, 0);
    expect(board.slots.firstWhere((slot) => slot.id == 'back').r, 0);
    expect(board.slots.firstWhere((slot) => slot.id == 'query').r, -1);
    expect(board.slots.where((slot) => slot.id.startsWith('repo:')).length, 16);
    expect(
      repoMenuIds(private: false, owned: false),
      isNot(contains('credentials')),
    );
    expect(repoMenuIds(private: true, owned: false), contains('credentials'));
    expect(repoMenuIds(private: false, owned: true), contains('delete'));
    expect(
      repoMenuIds(private: true, owned: true),
      containsAll(['credentials', 'delete']),
    );
    expect(repoMenuIds(private: false, owned: false), contains('versions'));
    expect(cardBoard(repoMenuIds(private: false, owned: false)).length, 7);
  });

  test('branches stay on one ring until the list outgrows it', () {
    final few = branchesBoard(tick: 1, page: 0, names: const ['main', 'dev']);
    expect(few.slots.where((slot) => slot.id.startsWith('branch:')).length, 2);
    expect(few.canZoomIn, isFalse);
    expect(few.slots.where((slot) => slot.id == 'prev'), isEmpty);
    final many = branchesBoard(
      tick: 1,
      page: 0,
      names: [for (var i = 0; i < 8; i++) 'b$i'],
    );
    expect(many.slots.where((slot) => slot.id.startsWith('branch:')).length, 6);
    expect(many.canZoomIn, isTrue);
    final paged = branchesBoard(
      tick: scaleTickMax,
      page: 0,
      names: [for (var i = 0; i < 40; i++) 'feature/$i'],
    );
    expect(paged.pages, greaterThan(1));
    expect(paged.slots.where((slot) => slot.id == 'next'), isNotEmpty);
    expect(paged.canZoomIn, isFalse);
  });

  test('a repo card reads the link, branches and who can see it', () {
    final repo = RegistryRepo.fromJson({
      'uuid': 'repo-1',
      'icon_uuid': '',
      'platform': 'Github',
      'repository_url': 'https://github.com/pepe/unit.git',
      'is_public_repository': false,
      'child_unit_count': 3,
      'sync_status': 'Updated',
      'sync_last_datetime': '2026-03-04T05:06:07Z',
      'create_datetime': '2026-01-02T03:04:05Z',
      'last_update_datetime': '2026-02-03T04:05:06Z',
      'creator_uuid': 'user-should-stay-out',
      'branches': ['main', 'dev'],
      'latest_release': {'tag_name': 'v2', 'asset_count': 3},
    });
    expect(repo.platform, 'Github');
    expect(repo.public, isFalse);
    expect(repo.childUnitCount, 3);
    expect(repo.branches, ['main', 'dev']);
    expect(repo.latestRelease?.tag, 'v2');
    expect(repo.latestRelease?.assetCount, 3);
    final lines = [for (final page in repoSummaries(repo, 'ru')) ...page.lines]
        .join('\n');
    expect(repo.creatorUuid, 'user-should-stay-out');
    expect(repoOwnedBy(repo, 'user-should-stay-out'), isTrue);
    expect(repoOwnedBy(repo, 'other'), isFalse);
    expect(lines.contains('user-should-stay-out'), isFalse);
    expect(lines.contains('Приватный · Гитхаб'), isTrue);
    expect(lines.contains('Обновлён · 2026.03.04 05:06'), isTrue);
    expect(lines.contains('Ветки 2'), isTrue);
    expect(lines.contains('Создан 2026.01.02 03:04'), isTrue);
    expect(lines.contains('Изменён 2026.02.03 04:05'), isTrue);
    expect(lines.contains('Github'), isFalse);
    final english = [
      for (final page in repoSummaries(repo, 'en')) ...page.lines,
    ].join('\n');
    expect(english.contains('Private · GitHub'), isTrue);
    expect(english.contains('Branches 2'), isTrue);
    expect(shortStamp(repo.created), '2026.01.02 03:04');
    final slot = repoMark(id: 'card', repo: repo, language: 'ru', q: 0, r: 0);
    expect(slot.footerLeft, '3 шт.');
    expect(slot.sideRight, isNull);
    expect(slot.sideLeft, isNull);
    expect(slot.footer, 'Приватный');
    expect(slotLabel(slot), 'github.com/pepe/unit');
  });

  test('repo list sends url sort and both filters', () async {
    final capture = _Capture();
    final api = PepeunitApi('https://devunit.pepeunit.com', client: capture);
    await api.repos(
      token: 't',
      offset: 16,
      limit: 16,
      search: ' pepe ',
      order: 'asc',
      public: false,
      hasManifest: true,
    );
    final query = capture.uri!.queryParameters;
    expect(query['order_by_repository_url'], 'asc');
    expect(query['search_string'], 'pepe');
    expect(query['is_public_repository'], 'false');
    expect(query['is_have_front_unit_yml'], 'true');
    expect(query['offset'], '16');
    expect(query.containsKey('creator_uuid'), isFalse);
    expect(query.containsKey('order_by_create_date'), isFalse);
    expect(query.containsKey('order_by_last_update'), isFalse);
    expect(capture.uri!.path, '/api/v1/repos');
    await api.repos(
      token: 't',
      offset: 0,
      limit: 16,
      search: '',
      order: RepoQuery().order,
    );
    expect(capture.uri!.queryParameters['order_by_child_unit_count'], 'desc');
    expect(
      capture.uri!.queryParameters,
      isNot(contains('order_by_repository_url')),
    );
  });

  test('a repository link is http(s) and ends with .git', () {
    expect(repoUrlOk('https://github.com/pepe/unit.git'), isTrue);
    expect(repoUrlOk(' http://git.local:3000/a/b.git '), isTrue);
    expect(repoUrlOk('https://github.com/pepe/unit'), isFalse);
    expect(repoUrlOk('ftp://github.com/pepe/unit.git'), isFalse);
    expect(repoUrlOk('github.com/pepe/unit.git'), isFalse);
    expect(repoUrlOk('https://github.com/pepe/unit.GIT'), isFalse);
    expect(repoUrlOk('https://.git'), isFalse);
    expect(repoUrlOk('https:///.git'), isFalse);
    expect(repoUrlOk('https://github.com/pe pe/unit.git'), isFalse);
    expect(repoUrlOk(''), isFalse);
  });

  test('the add form asks for credentials only on a private repository', () {
    expect(repoCreateIds(public: true), [
      'url',
      'platform',
      'access',
      'create',
    ]);
    expect(repoCreateIds(public: false), [
      'url',
      'platform',
      'access',
      'credentials',
      'create',
    ]);
    expect(registryMenuIds, ['add', 'search']);
    final board = cardBoard(registryMenuIds);
    expect(board.length, 3);
    expect(board.last.id, 'back');
  });

  test('create sends credentials only with a private repository', () async {
    final capture = _Capture();
    final api = PepeunitApi('https://devunit.pepeunit.com', client: capture);
    await api.createRepo(
      't',
      url: 'https://github.com/a/b.git',
      platform: 'Github',
      public: true,
    );
    expect(capture.method, 'POST');
    expect(capture.uri!.path, '/api/v1/repos');
    expect(capture.body, {
      'repository_url': 'https://github.com/a/b.git',
      'platform': 'Github',
      'is_public_repository': true,
    });
    await api.createRepo(
      't',
      url: 'https://gitlab.com/a/b.git',
      platform: 'Gitlab',
      public: false,
      username: 'u',
      pat: 'p',
    );
    expect(capture.body, {
      'repository_url': 'https://gitlab.com/a/b.git',
      'platform': 'Gitlab',
      'is_public_repository': false,
      'credentials': {'username': 'u', 'pat_token': 'p'},
    });
  });

  testWidgets('the section opens on a menu with add and search', (
    tester,
  ) async {
    final model = AppModel(store: MemoryVaultStore(), api: (_) => _RepoApi());
    await model.load();
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: RegistryMenuPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Добавить репозиторий'), findsOneWidget);
    expect(find.bySemanticsLabel('Поиск'), findsOneWidget);
    expect(find.bySemanticsLabel('Назад'), findsOneWidget);
  });

  testWidgets(
    'private repository credentials are entered and sent on one screen',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final capture = _Capture();
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (origin) => PepeunitApi(origin, client: capture),
      );
      await model.load();
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          role: 'User',
          active: true,
        ),
      );
      final router = GoRouter(
        initialLocation: '/registry/new',
        routes: [
          GoRoute(
            path: '/registry/new',
            builder: (_, _) => const RegistryCreatePage(),
          ),
          GoRoute(
            path: '/registry/repo/:uuid',
            builder: (_, state) => Text('repo ${state.pathParameters['uuid']}'),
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
      final url = find.byKey(const ValueKey('repo-url'));
      final username = find.byKey(const ValueKey('repo-create-name'));
      final token = find.byKey(const ValueKey('repo-create-token'));
      final submit = find.widgetWithText(FilledButton, 'Добавить');
      final public = find.widgetWithText(OutlinedButton, 'Публичный');
      final private = find.widgetWithText(OutlinedButton, 'Приватный');
      final selected = find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      );
      expect(find.ancestor(of: public, matching: selected), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNWidgets(4));
      expect(find.byType(SlantedChoices), findsNothing);
      expect(
        tester.getTopLeft(submit).dy,
        greaterThan(tester.getBottomLeft(private).dy),
      );
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(username, findsNothing);
      expect(token, findsNothing);
      await tester.enterText(url, 'nope');
      await tester.pump();
      expect(find.text('Нужна ссылка http(s):// … .git'), findsOneWidget);
      await tester.enterText(url, ' https://github.com/pepe/unit.git ');
      final github = find.widgetWithText(OutlinedButton, 'Гитхаб');
      await tester.tap(github);
      await tester.tap(private);
      await tester.pumpAndSettle();
      expect(find.ancestor(of: private, matching: selected), findsOneWidget);
      expect(find.ancestor(of: github, matching: selected), findsOneWidget);
      expect(router.state.uri.path, '/registry/new');
      expect(tester.widget<TextField>(token).obscureText, isTrue);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.enterText(username, ' bob ');
      await tester.enterText(token, ' example-token ');
      await tester.pumpAndSettle();
      final show = find.byTooltip('Показать значение');
      await tester.ensureVisible(show);
      await tester.tap(show);
      await tester.pumpAndSettle();
      final revealed = tester.widget<TextField>(token);
      expect(revealed.obscureText, isFalse);
      expect(revealed.focusNode!.hasFocus, isTrue);
      expect(revealed.controller!.text, ' example-token ');
      await tester.tap(public);
      await tester.pumpAndSettle();
      expect(token, findsNothing);
      await tester.tap(private);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(token).obscureText, isTrue);
      expect(
        tester.widget<TextField>(token).controller!.text,
        ' example-token ',
      );
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      expect(
        tester.widget<FilledButton>(submit).style!.backgroundColor!.resolve({}),
        addColor,
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(capture.method, 'POST');
      expect(capture.body, {
        'repository_url': 'https://github.com/pepe/unit.git',
        'platform': 'Github',
        'is_public_repository': false,
        'credentials': {'username': 'bob', 'pat_token': 'example-token'},
      });
      expect(find.text('repo u1'), findsOneWidget);
    },
  );

  testWidgets('the credentials screen holds the name and the token', (
    tester,
  ) async {
    final model = AppModel(store: MemoryVaultStore(), api: (_) => _RepoApi());
    await model.load();
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: RegistryCredsPage(draft: RepoCredsDraft(username: 'bob')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final token = find.byKey(const ValueKey('repo-create-token'));
    expect(tester.widget<TextField>(token).obscureText, isTrue);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(token).obscureText, isFalse);
    expect(find.text('bob'), findsOneWidget);
  });

  testWidgets('repo actions stay accessible in one row on narrow screens', (
    tester,
  ) async {
    final api = _RepoApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        active: true,
      ),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final back = find.byKey(const ValueKey('workspace-back'));
    Finder action(String hint) => find.byWidgetPredicate(
      (widget) => widget is CatalogButton && widget.hint == hint,
    );
    for (final (width, scale, compact) in [
      (320.0, 1.0, true),
      (360.0, 1.0, true),
      (540.0, 1.0, true),
      (800.0, 1.5, true),
      (1100.0, 1.0, false),
    ]) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const RepoPage(uuid: 'r1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(back.hitTestable(), findsOneWidget);
      expect(
        find.text(compact ? 'unit' : 'gitlab.com/pepe/unit'),
        findsOneWidget,
      );
      for (final hint in ['sync', 'card', 'unit']) {
        final control = action(hint);
        final button = tester.widget<CatalogButton>(control);
        expect(button.iconOnly, compact);
        expect(control.hitTestable(), findsOneWidget);
        if (compact) {
          expect(tester.getSize(control), const Size.square(44));
          expect(tester.getCenter(control).dy, tester.getCenter(back).dy);
          expect(find.byTooltip(button.label), findsOneWidget);
        } else {
          expect(find.text(button.label), findsOneWidget);
        }
      }
      if (width == 360) {
        final reads = api.repoReads;
        await tester.tap(action('card'));
        await tester.pumpAndSettle();
        expect(api.repoReads, reads + 1);
      }
    }
  });

  testWidgets(
    'the repo workspace groups sync and firmware and hides version filters',
    (tester) async {
      final api = _RepoApi()
        ..additional = const RegistryRepo(
          uuid: 'r2',
          iconUuid: '',
          platform: 'Github',
          repositoryUrl: 'https://github.com/pepe/plain.git',
          public: true,
          branches: [],
        );
      final opened = <Uri>[];
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        openLink: (url) async => opened.add(url),
      );
      await model.load();
      model.vault.instances.add(
        InstanceRecord(
          url: devInstanceUrl,
          token: 't',
          role: 'User',
          active: true,
        ),
      );
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: RegistryPage(scope: 1)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Фильтры'), findsOneWidget);
      expect(find.text('Публичные'), findsNothing);
      expect(find.text('Добавить репозиторий'), findsOneWidget);
      expect(find.bySemanticsLabel('unit'), findsOneWidget);
      expect(find.bySemanticsLabel('plain'), findsOneWidget);
      expect(find.text('gitlab.com/pepe/unit'), findsOneWidget);
      expect(find.text('github.com/pepe/plain'), findsOneWidget);
      expect(find.byType(CatalogCard), findsNothing);
      expect(find.text('Платформа'), findsOneWidget);
      expect(find.text('Аппараты'), findsOneWidget);
      final middle = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kMiddleMouseButton,
      );
      await middle.down(tester.getCenter(find.text('unit')));
      await middle.up();
      await tester.pumpAndSettle();
      expect(opened.removeLast().path, '/registry/repo/r1');
      final search = find.byKey(const ValueKey('registry-search'));
      final filters = find.byWidgetPredicate(
        (widget) => widget is CatalogButton && widget.hint == 'catalog-filters',
      );
      final pagination = find.byType(CatalogPagination);
      expect(tester.getCenter(search).dy, tester.getCenter(filters).dy);
      expect(tester.getCenter(search).dy, tester.getCenter(pagination).dy);
      expect(tester.getSize(search).height, tester.getSize(filters).height);
      expect(tester.getSize(filters).height, tester.getSize(pagination).height);
      await tester.tap(find.text('Фильтры'));
      await tester.pumpAndSettle();
      expect(find.text('Публичные'), findsOneWidget);
      expect(find.text('Приватные'), findsOneWidget);
      expect(find.text('А-Я'), findsOneWidget);
      await tester.enterText(search, 'pepeunit-registry-search-query');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(model.repoQuery.text, 'pepeunit-registry-search-query');
      expect(
        tester.widget<TextField>(search).controller!.text,
        model.repoQuery.text,
      );
      await tester.tap(find.text('Публичные'));
      await tester.pumpAndSettle();
      final beforeEmpty = api.repoLists;
      await tester.tap(find.text('Приватные'));
      await tester.pumpAndSettle();
      expect(api.repoLists, beforeEmpty);
      expect(find.text('Ничего не найдено'), findsOneWidget);
      expect(find.text('0 из 0'), findsOneWidget);
      await tester.tap(find.text('Публичные'));
      await tester.pumpAndSettle();
      expect(api.repoLists, beforeEmpty + 1);
      expect(find.bySemanticsLabel('unit'), findsOneWidget);

      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpAndSettle();
      expect(tester.getCenter(search).dy, tester.getCenter(filters).dy);
      expect(tester.getCenter(filters).dy, tester.getCenter(pagination).dy);
      expect(tester.getSize(search).width, greaterThan(140));
      expect(
        find.byTooltip('Добавить репозиторий').hitTestable(),
        findsOneWidget,
      );
      await tester.binding.setSurfaceSize(null);

      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: RepoPage(uuid: 'r1')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ветки и версии'), findsOneWidget);
      expect(find.text('Учётные данные'), findsNothing);
      expect(find.text('Удалить'), findsNothing);
      expect(find.text('Последний релиз · v1.2'), findsOneWidget);
      expect(find.text('Синхронизировать репо'), findsOneWidget);
      expect(find.text('Создать аппарат'), findsOneWidget);
      expect(find.text('gitlab.com/pepe/unit'), findsOneWidget);
      expect(find.text('v1.2'), findsOneWidget);
      expect(find.text('Прошивка'), findsOneWidget);
      expect(find.text('Weather station'), findsOneWidget);
      expect(find.text('sensor'), findsOneWidget);
      expect(find.text('linux-amd64'), findsOneWidget);
      expect(find.text('linux-arm64'), findsOneWidget);
      expect(find.text('esp32c61'), findsOneWidget);
      expect(find.text('Room temperature sampling.'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('repo-sync-tile')),
          matching: find.byKey(const ValueKey('repo-sync-status')),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('2026.01.02'), findsNothing);
      expect(find.textContaining('2026.02.03'), findsNothing);
      expect(find.bySemanticsLabel('Копировать адрес'), findsNothing);

      final git = find.byKey(const ValueKey('repo-git-link'));
      await tester.ensureVisible(git);
      final gitBounds = tester.getRect(git);
      expect(
        gitBounds.width,
        tester.getSize(find.byType(DetailPortrait)).width,
      );
      await tester.tapAt(Offset(gitBounds.right - 8, gitBounds.center.dy));
      await tester.pumpAndSettle();
      expect(opened.single.toString(), 'https://gitlab.com/pepe/unit');

      for (final (label, destination) in [
        ('v1.2', 'https://gitlab.com/pepe/unit/-/releases/v1.2'),
        ('test/v2', 'https://gitlab.com/pepe/unit/-/tags/test%2Fv2'),
      ]) {
        final link = find.text(label);
        await tester.ensureVisible(link);
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(opened.last.toString(), destination);
      }

      final versionSearch = find.byKey(const ValueKey('tag-search'));
      final versionFilters = find.bySemanticsLabel('Фильтры');
      final branch = find.byType(WorkspaceSelect<String>);
      expect(branch, findsNothing);
      expect(find.text('Только релизы'), findsNothing);
      expect(
        tester.getCenter(versionSearch).dy,
        tester.getCenter(versionFilters).dy,
      );
      expect(
        tester.getCenter(versionSearch).dy,
        tester.getCenter(pagination).dy,
      );
      await tester.ensureVisible(versionFilters);
      await tester.tap(versionFilters);
      await tester.pumpAndSettle();
      await tester.ensureVisible(branch);
      await tester.tap(branch);
      await tester.pumpAndSettle();
      await tester.tap(find.text('main').last);
      await tester.pumpAndSettle();
      expect(api.tagBranches, [null, 'main']);
      expect(find.text('v1.2'), findsOneWidget);

      ErrorCatalog.learn({'GIT_PLATFORM_REQUEST_FAILED': 377101});
      addTearDown(ErrorCatalog.forget);
      api.syncFailure = 'PUER377101: Git Platform Client Error: fetch failed';
      final refresh = find.widgetWithText(CatalogButton, 'Обновить');
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      final syncTile = find.byKey(const ValueKey('repo-sync-tile'));
      expect(tester.widget<WorkspaceSurface>(syncTile).isError, isTrue);
      expect(find.text(api.syncFailure!), findsNothing);
      expect(
        find.text(
          'Запрос к Git-платформе не удался. Проверьте адрес '
          'репозитория и повторите позже.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(syncTile).dy,
        lessThan(tester.getTopLeft(find.text('Прошивка')).dy),
      );

      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final copy = find.descendant(
        of: syncTile,
        matching: find.widgetWithText(CatalogButton, 'Скопировать'),
      );
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pump();
      expect(copied, api.syncFailure);
    },
  );

  testWidgets('update copy watches the repo until it leaves updating', (
    tester,
  ) async {
    final api = _WatchApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: RepoPage(uuid: 'r1')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('v1.2'), findsOneWidget);
    final initialReads = api.tagBranches.length;
    final sync = find.bySemanticsLabel('Синхронизировать репо');
    await tester.ensureVisible(sync);
    await tester.tap(sync);
    await tester.pump();
    expect(api.watches, 1);
    expect(api.tagBranches, hasLength(initialReads));
    expect(find.byKey(const ValueKey('repo-sync-status')), findsOneWidget);
    expect(
      tester
          .widget<WorkspaceStatusText>(
            find.byKey(const ValueKey('repo-sync-status')),
          )
          .label,
      '1:00',
    );
    expect(
      tester
          .widget<TextButton>(
            find.ancestor(
              of: find.text('Синхронизировать репо'),
              matching: find.byType(TextButton),
            ),
          )
          .onPressed,
      isNull,
    );

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(api.watches, 2);
    expect(api.tagBranches, hasLength(initialReads + 1));
    expect(find.text('v1.3'), findsOneWidget);
    expect(
      tester
          .widget<WorkspaceStatusText>(
            find.byKey(const ValueKey('repo-sync-status')),
          )
          .label,
      'Обновлён',
    );
    expect(
      tester
          .widget<TextButton>(
            find.ancestor(
              of: find.text('Синхронизировать репо'),
              matching: find.byType(TextButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('refresh reloads repository versions and retains the search', (
    tester,
  ) async {
    final api = _RepoApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        active: true,
      ),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(
          home: RepoPage(uuid: 'r1', initialBranch: 'main'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('tag-search'));
    await tester.ensureVisible(search);
    await tester.enterText(search, 'v1');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('v1.2'), findsOneWidget);
    final reads = api.tagBranches.length;

    api.listedTag = 'v1.3';
    final refresh = find.text('Обновить');
    await tester.ensureVisible(refresh);
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(api.tagBranches, hasLength(reads + 1));
    expect(api.tagBranches.last, 'main');
    expect(api.tagSearches.last, 'v1');
    expect(tester.widget<TextField>(search).controller!.text, 'v1');
    expect(find.text('v1.3'), findsOneWidget);
    expect(find.text('v1.2'), findsNothing);
  });

  testWidgets('unit creation reuses the repository chosen in the registry', (
    tester,
  ) async {
    final api = _RepoApi();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    await model.load();
    model.vault.instances.add(
      InstanceRecord(
        url: devInstanceUrl,
        token: 't',
        role: 'User',
        active: true,
      ),
    );
    final router = GoRouter(
      initialLocation: '/units/new',
      routes: [
        GoRoute(
          path: '/units/new',
          builder: (_, _) => const UnitCreatePage(),
          routes: [
            GoRoute(
              path: 'repo',
              builder: (_, _) => const RegistryPage(scope: 1, forUnit: true),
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
    await tester.tap(find.bySemanticsLabel('Выбрать репозиторий'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('unit'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<WorkspaceSelect<String>>(find.byType(WorkspaceSelect<String>))
          .value,
      'main',
    );
    expect(api.repoReads, 0);
  });
}

class _RepoApi extends PepeunitApi {
  _RepoApi() : super('https://devunit.pepeunit.com');
  String? syncFailure;
  RegistryRepo? additional;
  var repoLists = 0;
  var repoReads = 0;
  var listedTag = 'v1.2';
  final tagBranches = <String?>[];
  final tagSearches = <String>[];

  @override
  Future<({int count, List<RepoTag> tags})> repositoryTags(
    String token,
    String uuid, {
    String? branch,
    bool releasesOnly = false,
    String search = '',
    int offset = 0,
    int limit = 100,
  }) async {
    tagBranches.add(branch);
    tagSearches.add(search);
    return (
      count: 2,
      tags: <RepoTag>[
        RepoTag(
          uuid: 't1',
          tag: listedTag,
          branches: const ['main'],
          hasRelease: true,
          assetCount: 2,
        ),
        const RepoTag(
          uuid: 't2',
          tag: 'test/v2',
          branches: ['main'],
          hasRelease: false,
          assetCount: 0,
        ),
      ],
    );
  }

  RegistryRepo get _sample => RegistryRepo(
    uuid: 'r1',
    iconUuid: '',
    platform: 'Gitlab',
    repositoryUrl: 'https://gitlab.com/pepe/unit.git',
    public: true,
    branches: const ['main'],
    hasManifest: true,
    manifest: const RepoManifest(
      name: 'Weather station',
      description: 'Room temperature sampling.',
      type: 'sensor',
      platforms: [
        'linux-amd64',
        'linux-arm64',
        'esp8266',
        'esp32',
        'esp32s2',
        'esp32s3',
        'esp32c2',
        'esp32c3',
        'esp32c5',
        'esp32c6',
        'esp32c61',
      ],
    ),
    created: '2026-01-02T03:04:05Z',
    updated: '2026-02-03T04:05:06Z',
    syncStatus: syncFailure == null ? 'Updated' : 'Error',
    syncError: syncFailure,
    latestRelease: const RepoReleaseSummary(tag: 'v1.2', assetCount: 2),
  );

  @override
  Future<({int count, List<RegistryRepo> repos})> repos({
    required String token,
    required int offset,
    required int limit,
    required String search,
    required String order,
    String? creatorUuid,
    bool? public,
    bool? hasManifest,
  }) async {
    repoLists++;
    final repos = [_sample, ?additional];
    return (count: repos.length, repos: repos);
  }

  @override
  Future<RegistryRepo> readRepo(String token, String uuid) async {
    repoReads++;
    return _sample;
  }
}

class _WatchApi extends _RepoApi {
  var watches = 0;
  var _armed = false;

  RegistryRepo _copy(String status) => RegistryRepo(
    uuid: 'r1',
    iconUuid: '',
    platform: 'Gitlab',
    repositoryUrl: 'https://gitlab.com/pepe/unit.git',
    public: true,
    branches: const ['main'],
    syncStatus: status,
  );

  @override
  Future<void> updateLocalRepository(String token, String uuid) async {
    _armed = true;
  }

  @override
  Future<RegistryRepo> readRepo(String token, String uuid) async {
    if (!_armed) return _copy('Updated');
    watches++;
    if (watches >= 2) listedTag = 'v1.3';
    return _copy(watches < 2 ? 'Processing' : 'Updated');
  }
}

class _Capture extends http.BaseClient {
  Uri? uri;
  String? method;
  Object? body;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    uri = request.url;
    method = request.method;
    if (request is http.Request && request.body.isNotEmpty) {
      body = jsonDecode(request.body);
    }
    return http.StreamedResponse(
      Stream<List<int>>.value(
        utf8.encode(
          request.method == 'POST' ? '{"uuid":"u1"}' : '{"count":0,"repos":[]}',
        ),
      ),
      200,
    );
  }
}
