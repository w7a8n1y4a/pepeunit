import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/client_version.dart';
import 'package:pepeunit_client/features/network/network_search_page.dart';
import 'package:pepeunit_client/features/library/doc_find_bar.dart';
import 'package:pepeunit_client/features/library/about_text.dart';
import 'package:pepeunit_client/features/library/doc_search_panel.dart';
import 'package:pepeunit_client/features/library/docs_page.dart';
import 'package:pepeunit_client/features/library/library_modal.dart';
import 'package:pepeunit_client/features/library/tip_modal.dart';
import 'package:pepeunit_client/features/units/firmware_markdown.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/hive/bevel.dart';
import 'package:pepeunit_client/hive/hex_motion.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/features/library/md_view.dart';
import 'package:pepeunit_client/library/library.dart';
import 'package:pepeunit_client/library/markdown.dart';
import 'package:pepeunit_client/main.dart';

import 'support/local_account.dart';

DocsTree _tree(Map<String, String> files) {
  return DocsTree.build(
    keys: files.keys,
    language: 'ru',
    read: (key) => files[key]!,
  );
}

void main() {
  test('the sidebar binds files to names, a missing file is left out', () {
    final tree = _tree({
      'docs/ru/a/one.md': '# Первая\n',
      'docs/ru/a/deep/two.md': '# Вторая\n',
      'docs/ru/top.md': '# Верхняя\n',
      'docs/ru/lonely.md': '# Одинокая\n',
      'docs/ru/sidebar.json': '''[
        { "text": "Раздел", "items": [
          { "text": "Один", "link": "/a/one" },
          { "text": "Папка", "collapsed": true, "items": [
            { "text": "Два", "link": "/a/deep/two.md" },
            { "text": "Нет такой", "link": "/a/missing" }
          ] },
          { "text": "Пустая", "items": [ { "text": "Нет", "link": "/none" } ] }
        ] },
        { "text": "Верх", "link": "/top" }
      ]''',
    });
    final root = tree.sidebar;
    expect([for (final n in root) n.text], ['Раздел', 'Верх']);
    expect(root[1].path, 'top');
    expect(root[1].isGroup, isFalse);
    final group = root[0];
    expect([for (final n in group.items) n.text], ['Один', 'Папка']);
    expect(group.items[0].path, 'a/one');
    final folder = group.items[1];
    expect(folder.collapsed, isTrue);
    expect([for (final n in folder.items) n.text], ['Два']);
    expect(folder.items.single.path, 'a/deep/two');
    // A row keeps its place in the file when another is left out.
    expect(folder.id, '0.1');
    expect(folder.items.single.id, '0.1.0');
    expect(tree.first!.path, 'a/one');
    expect(tree.groupsOf('a/deep/two'), ['0', '0.1']);
    expect(tree.groupsOf('top'), isEmpty);
    // The title of an article is its heading, not its row.
    expect(tree.article('a/deep/two')!.title, 'Вторая');
    // A file no row links to is not in the tree, a link still reaches it.
    expect(tree.groupsOf('lonely'), isEmpty);
    expect(tree.article('lonely'), isNotNull);
    expect(resolveDocLink('/lonely', tree: tree)!.article!.path, 'lonely');
  });

  test('a sidebar that is not a list of named rows is an error', () {
    bool all(String _) => true;
    expect(() => parseSidebar('{}', all), throwsFormatException);
    expect(() => parseSidebar('[1]', all), throwsFormatException);
    expect(() => parseSidebar('[{"link": "/a"}]', all), throwsFormatException);
    expect(() => parseSidebar('[', all), throwsFormatException);
    expect(parseSidebar('[]', all), isEmpty);
  });

  test('a link finds its article from where the text stands', () {
    final tree = _tree({
      'docs/ru/a/one.md': '# Первая\n',
      'docs/ru/a/two.md': '# Вторая\n',
      'docs/ru/b/three.md': '# Третья\n',
    });
    String? at(String url, [String? from]) =>
        resolveDocLink(url, tree: tree, from: from)?.article?.path;
    expect(at('/b/three'), 'b/three');
    expect(at('/b/three.md'), 'b/three');
    expect(at('/b/three/'), 'b/three');
    expect(at('two', 'a/one'), 'a/two');
    expect(at('../b/three', 'a/one'), 'b/three');
    expect(at('/missing'), isNull);
    expect(resolveDocLink('#Часть')!.anchor, 'часть');
    expect(resolveDocLink('#'), isNull);
    expect(resolveDocLink('https://x.y')!.outside, Uri.parse('https://x.y'));
    expect(resolveDocLink('/b/three#раздел', tree: tree)!.anchor, 'раздел');
  });

  test('another language falls back to Russian path by path', () {
    final files = {
      'docs/ru/a.md': '# Русская\n',
      'docs/ru/b.md': '# Вторая\n',
      'docs/en/a.md': '# English\n',
      'docs/ru/sidebar.json':
          '[{"text": "А", "link": "/a"}, {"text": "Б", "link": "/b"}]',
    };
    final tree = DocsTree.build(
      keys: files.keys,
      language: 'en',
      read: (key) => files[key]!,
    );
    expect(tree.article('a')!.title, 'English');
    expect(tree.article('b')!.title, 'Вторая');
    // No English sidebar: the Russian one serves.
    expect([for (final n in tree.sidebar) n.text], ['А', 'Б']);
    files['docs/en/sidebar.json'] = '[{"text": "B", "link": "/b"}]';
    final own = DocsTree.build(
      keys: files.keys,
      language: 'en',
      read: (key) => files[key]!,
    );
    expect([for (final n in own.sidebar) n.text], ['B']);
  });

  test('a tip belongs to a screen by its route pattern', () {
    expect(tipScreenOf('/'), 'home');
    expect(tipScreenOf('/library'), 'library');
    expect(tipScreenOf('/units/:uuid/io/:io'), 'units.uuid.io.io');
    expect(tipCellOk('people'), isTrue);
    expect(tipCellOk('notice:3f'), isFalse);
    expect(tipCellOk('dir:deployment/docker'), isFalse);
  });

  test('a tip is found by screen and cell, a shared one and Russian serve', () {
    final library = Library.fromTexts({
      'tooltip/ru/home.people.md': 'a',
      'tooltip/ru/common.back.md': 'b',
      'tooltip/ru/units.search.unit.md': 'c',
    });
    expect(library.tipKey('ru', 'home', 'people'), endsWith('home.people.md'));
    expect(library.tipKey('ru', 'units', 'back'), endsWith('common.back.md'));
    expect(library.tipKey('en', 'home', 'people'), contains('/ru/'));
    expect(
      library.tipKey('ru', 'units.search', 'unit:3f'),
      endsWith('units.search.unit.md'),
    );
    expect(library.tipKey('ru', 'home', 'nothing'), isNull);
  });

  group('bundled texts', () {
    late Library library;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      library = Library.instance;
      await library.load();
    });

    test('the documentation folders are the ones in pubspec', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final lang in ['ru', 'en']) {
        final root = Directory('docs/$lang');
        for (final entity in root.listSync(recursive: true)) {
          if (entity is! Directory) continue;
          final path = entity.path;
          expect(pubspec, contains('- $path/'), reason: path);
        }
        expect(pubspec, contains('- docs/$lang/sidebar.json'));
      }
      expect(pubspec, isNot(contains('docs/ru/definitions.md')));
      expect(pubspec, isNot(contains('docs/ru/conception/')));
      expect(pubspec, isNot(contains('docs/ru/index.md')));
    });

    final sidebarTitles = {
      'ru': [
        'Пользователю',
        'Развёртывание',
        'Разработчику Unit',
        'Разработчику Pepeunit',
      ],
      'en': [
        'For users',
        'Deployment',
        'Unit developers',
        'Pepeunit developers',
      ],
    };

    for (final lang in ['ru', 'en']) {
      test(
        'the $lang sidebar lists every bundled article once, and only them',
        () async {
          final tree = await library.docs(lang);
          final intro = lang == 'ru' ? 'О проекте' : 'About Pepeunit';
          expect(tree.sidebar.first.text, intro);
          expect(tree.first?.path, 'introduction');
          expect(
            [for (final n in tree.sidebar) n.text],
            [intro, ...sidebarTitles[lang]!, 'Roadmap'],
          );
          expect(tree.article('definitions'), isNull);
          expect(tree.article('conception/overview'), isNull);
          expect(tree.article('development-pepeunit/maps'), isNotNull);
          expect(tree.article('user/start'), isNotNull);
          // The file is read as written: a mistyped link would be left out of
          // the tree without a word, so every link is checked against the
          // files.
          final listed = <String>[];
          void walk(Object? rows) {
            for (final row in rows as List) {
              final link = (row as Map)['link'] as String?;
              if (link != null) {
                listed.add(docPathOf(link));
                expect(
                  File('docs/$lang/${docPathOf(link)}.md').existsSync(),
                  isTrue,
                  reason: link,
                );
              }
              if (row['items'] != null) walk(row['items']);
            }
          }

          walk(jsonDecode(File('docs/$lang/sidebar.json').readAsStringSync()));
          expect(listed.toSet().length, listed.length, reason: 'a link twice');
          expect(
            tree.articles.map((a) => a.path).toSet(),
            listed.toSet(),
            reason: 'an article has no row, or a row has no article',
          );
        },
      );

      test(
        'every $lang article opens with its title and its links lead somewhere',
        () async {
          final tree = await library.docs(lang);
          final docs = {
            for (final article in tree.articles)
              article.path: parseMarkdown(article.source),
          };
          final link = RegExp(r'\]\(([^)\s]*)\)');
          final broken = <String>[];
          for (final article in tree.articles) {
            final doc = docs[article.path]!;
            final first = doc.blocks.first;
            if (first is! MdHeading || first.level != 1) {
              broken.add('${article.path}: no title first');
            }
            for (final match in link.allMatches(article.source)) {
              final url = match.group(1)!;
              if (url.startsWith('http') || url.startsWith('mailto:')) continue;
              // Pictures wait for the schemas to be brought up to date.
              if (url.startsWith('/schemas/')) continue;
              final hash = url.indexOf('#');
              var target = hash < 0 ? url : url.substring(0, hash);
              if (target.startsWith('/')) target = target.substring(1);
              if (target.isEmpty) target = article.path;
              final to = docs[target];
              if (to == null) {
                broken.add('${article.path}: $url');
                continue;
              }
              if (hash >= 0) {
                final anchor = url.substring(hash + 1);
                if (!to.headings.any((h) => h.slug == anchor)) {
                  broken.add('${article.path}: $url');
                }
              }
            }
          }
          expect(broken, isEmpty);
        },
      );
    }

    test('the English documentation mirrors the Russian one', () {
      List<File> files(String lang) =>
          Directory('docs/$lang')
              .listSync(recursive: true)
              .whereType<File>()
              .where((file) => file.path.endsWith('.md'))
              .toList();
      String rel(File file, String lang) =>
          file.path.substring('docs/$lang/'.length);
      final english = {for (final f in files('en')) rel(f, 'en'): f};
      final russian = {for (final f in files('ru')) rel(f, 'ru'): f};
      expect(english.keys.toSet(), russian.keys.toSet());
      final cyrillic = RegExp(r'[А-Яа-яЁё]');
      final off = <String>[];
      for (final entry in english.entries) {
        final text = entry.value.readAsStringSync();
        final other = russian[entry.key]!.readAsStringSync();
        List<int> levels(String source) {
          // Headings outside code fences, by level.
          var fenced = false;
          final out = <int>[];
          for (final line in source.split('\n')) {
            if (line.trimLeft().startsWith('```')) fenced = !fenced;
            if (fenced) continue;
            final head = RegExp(r'^(#{1,6}) ').firstMatch(line);
            if (head != null) out.add(head.group(1)!.length);
          }
          return out;
        }

        if (cyrillic.hasMatch(text)) off.add('${entry.key}: Russian letters');
        if (levels(text).join() != levels(other).join()) {
          off.add('${entry.key}: headings differ');
        }
      }
      expect(off, isEmpty);
    });

    for (final lang in ['ru', 'en']) {
      test('every $lang tip is bundled and not empty', () async {
        final files = Directory('tooltip/$lang')
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.md'))
            .toList();
        expect(files.length, greaterThan(300));
        for (final file in files) {
          final key = file.path.replaceAll('\\', '/');
          expect(library.has(key), isTrue, reason: key);
          expect((await library.text(key)).trim(), isNotEmpty, reason: key);
        }
      });

      test('every link of a $lang tip leads to an article', () async {
        final tree = await library.docs(lang);
        final link = RegExp(r'\]\(([^)\s]*)\)');
        final broken = <String>[];
        for (final file in Directory(
          'tooltip/$lang',
        ).listSync().whereType<File>()) {
          final text = file.readAsStringSync();
          for (final match in link.allMatches(text)) {
            final url = match.group(1)!;
            if (url.startsWith('http')) continue;
            if (resolveDocLink(url, tree: tree)?.article == null) {
              broken.add('${file.path}: $url');
            }
          }
        }
        expect(broken, isEmpty);
      });
    }

    test('the English tips mirror the Russian ones', () {
      Set<String> names(String lang) => {
        for (final file in Directory('tooltip/$lang').listSync())
          if (file is File && file.path.endsWith('.md'))
            file.uri.pathSegments.last,
      };
      expect(names('en'), names('ru'));
      final cyrillic = RegExp(r'[А-Яа-яЁё]');
      final off = [
        for (final file in Directory('tooltip/en').listSync())
          if (file is File && cyrillic.hasMatch(file.readAsStringSync()))
            file.path,
      ];
      expect(off, isEmpty, reason: 'Russian letters in an English tip');
    });
  });

  group('screens', () {
    // Controlled texts keep these gesture tests independent of the copy.
    final tips = {
      'tooltip/ru/common.shell-section.md': 'Подсказка раздела.',
      'tooltip/ru/common.back.md': 'Подсказка возврата.',
    };

    Future<AppModel> start(
      WidgetTester tester, {
      Map<String, String>? withTips,
      KeyFilePort? files,
      http.Client? client,
      Future<void> Function(Uri)? openLink,
      String? targetUrl,
    }) async {
      if (withTips != null) {
        final real = Library.instance;
        Library.instance = Library.fromTexts(withTips);
        addTearDown(() => Library.instance = real);
      }
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.runAsync(Library.instance.load);
      final store = MemoryVaultStore();
      useLocalAccount(store.vault);
      final model = AppModel(
        store: store,
        files: files,
        client: client,
        openLink: openLink,
      );
      await model.load();
      if (targetUrl != null) {
        model.vault.instances.add(InstanceRecord(url: targetUrl, active: true));
      }
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      return model;
    }

    Future<void> settle(WidgetTester tester) async {
      // Texts come from the bundle, which needs real time.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
    }

    final docsSections = find.byKey(const ValueKey('docs-sections'));
    final docsArticle = find.byKey(const ValueKey('docs-article'));
    final docsOutline = find.byKey(const ValueKey('docs-outline'));

    Future<void> scrollToSection(WidgetTester tester, String title) async {
      await tester.scrollUntilVisible(
        find.descendant(of: docsSections, matching: find.text(title)),
        180,
        scrollable: find.descendant(
          of: docsSections,
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'Library: documentation opens its own articles and returns to the main menu',
      (tester) async {
        await start(tester);
        for (final label in ['Документация', 'Инструменты', 'О приложении']) {
          expect(find.text(label), findsOneWidget);
        }
        for (final removed in ['Библиотека', 'Дерево 6 путей', 'Презентация']) {
          expect(find.text(removed), findsNothing);
        }
        await tester.tap(find.text('Документация'));
        await settle(tester);
        final docs = find.byType(DocsPage);
        expect(docs, findsOneWidget);
        expect(
          find.descendant(of: docs, matching: find.text('Документация')),
          findsNothing,
        );
        expect(find.text('Поиск по приложению'), findsNothing);
        expect(find.byType(MdView), findsOneWidget);
        expect(find.text('О проекте Pepeunit'), findsOneWidget);
        await scrollToSection(tester, 'Конфигурации Nginx');
        expect(find.text('Конфигурации Nginx'), findsOneWidget);
        expect(find.text('Развёртывание'), findsWidgets);
        // The article is always rendered: there is no switch to its source.
        expect(find.text('Рендер'), findsNothing);
        expect(find.text('Исходник'), findsNothing);
        expect(find.bySemanticsLabel('Закрыть'), findsNothing);
        expect(find.bySemanticsLabel('Назад'), findsNothing);
        // Groups the file leaves folded are folded.
        expect(find.text('Docker'), findsOneWidget);
        expect(find.text('Установка Docker и Compose'), findsNothing);
        await scrollToSection(tester, 'Docker');
        await tester.tap(find.text('Docker'));
        await tester.pumpAndSettle();
        expect(find.text('Установка Docker и Compose'), findsOneWidget);
        await tester.tap(find.text('Установка Docker и Compose'));
        await settle(tester);
        expect(find.text('Установка Docker и Compose'), findsWidgets);
        // Back follows the article history inside the reader.
        expect(find.text('Назад'), findsNothing);
        expect(find.bySemanticsLabel('Назад'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Назад'));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Назад'), findsNothing);
        await tester.tap(find.bySemanticsLabel('В федерацию'));
        await settle(tester);
        expect(find.byType(DocsPage), findsNothing);
        expect(find.text('Документация'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    Future<void> openDocs(WidgetTester tester, Size size) async {
      await start(tester);
      final router = GoRouter.of(
        tester.element(find.byType(NetworkSearchPage)),
      );
      tester.view.physicalSize = size;
      router.go('/library/docs');
      await settle(tester);
    }

    testWidgets('Library: the About header uses the bundled project image', (
      tester,
    ) async {
      await openDocs(tester, const Size(1440, 900));
      const artwork = AssetImage('web/images/pepeunit-og.jpg');
      final body = find.byType(MdView);
      expect(tester.widget<MdView>(body).doc.blocks.first, isA<MdImage>());
      final context = tester.element(body);
      await tester.runAsync(() => precacheImage(artwork, context));
      await tester.pumpAndSettle();
      final banner = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image == artwork,
      );
      expect(banner, findsOneWidget);
      expect(tester.getSize(banner).width, greaterThan(240));
      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(InteractiveViewer), matching: banner),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Library: the section tree takes the place of the desktop navigation',
      (tester) async {
        await openDocs(tester, const Size(960, 540));
        expect(find.text('Поиск по приложению'), findsNothing);
        expect(tester.getRect(docsSections).left, 12);
        expect(
          tester.getRect(docsArticle).left,
          greaterThan(tester.getRect(docsSections).right),
        );
        expect(
          tester.getRect(find.byType(MdView)).right,
          tester.getRect(docsArticle).right,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Library: the wide article fits its text and the outline fits its links',
      (tester) async {
        await openDocs(tester, const Size(1440, 900));
        expect(docsOutline, findsNothing);

        tester.view.physicalSize = const Size(1920, 900);
        GoRouter.of(tester.element(find.byType(DocsPage)))
            .go('/library/docs?doc=developer%2Ffiles%2Fstruct-unit-yml');
        await settle(tester);
        final article = tester.getRect(docsArticle);
        final sections = tester.getRect(docsSections);
        final outline = tester.getRect(docsOutline);
        expect(find.text('На этой странице'), findsOneWidget);
        expect(article.center.dx, 1920 / 2);
        expect(article.width, lessThan(1000));
        expect(sections.width, outline.width);
        expect(article.top, sections.top);
        expect(article.top, outline.top);
        expect(outline.height, lessThan(article.height / 2));
        expect(article.bottom, sections.bottom);
        expect(article.bottom, 900 - 12);
        expect(tester.widget<WorkspaceSurface>(docsArticle).grain, isNull);

        final body = find.byType(MdView);
        final paragraph = tester.getRect(
          find.descendant(of: body, matching: find.textContaining('Положите')),
        );
        expect(paragraph.left - article.left, lessThan(60));
        expect(article.right - paragraph.right, lessThan(40));
        final scrollable = find.descendant(
          of: body,
          matching: find.byType(Scrollable),
        );
        final position = tester
            .state<ScrollableState>(scrollable.first)
            .position;
        expect(position.pixels, 0);
        await tester.tap(
          find.descendant(
            of: docsOutline,
            matching: find.text('Проверка и публикация'),
          ),
        );
        await tester.pumpAndSettle();
        expect(position.pixels, greaterThan(0));

        tester.view.physicalSize = const Size(1920, 340);
        GoRouter.of(tester.element(find.byType(DocsPage)))
            .go(docsAddress(doc: 'deployment/instance-settings'));
        await settle(tester);
        final outlineScroll = find.descendant(
          of: docsOutline,
          matching: find.byType(Scrollable),
        );
        expect(
          tester.state<ScrollableState>(outlineScroll).position.maxScrollExtent,
          greaterThan(0),
        );
        expect(
          tester.getRect(docsOutline).bottom,
          lessThanOrEqualTo(tester.getRect(docsArticle).bottom),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Library: a phone has the text alone, the sidebar is a mark', (
      tester,
    ) async {
      await openDocs(tester, const Size(420, 800));
      expect(find.text('Развёртывание'), findsNothing);
      expect(find.byKey(const ValueKey('shell-navigation')), findsOneWidget);
      expect(
        tester.getRect(find.byType(MdView)).right,
        tester.getRect(docsArticle).right,
      );
      expect(tester.getRect(docsArticle).right, lessThan(420));
      expect(tester.getRect(docsArticle).bottom, 800 - 12);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: search leads to the article that has the words', (
      tester,
    ) async {
      await openDocs(tester, const Size(1200, 800));
      expect(find.byType(DocSearchPanel), findsNothing);
      await tester.tap(find.bySemanticsLabel('Поиск'));
      await tester.pumpAndSettle();
      expect(find.byType(DocSearchPanel), findsOneWidget);
      expect(find.text('Введите слова из статьи'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzzqqq');
      await tester.pumpAndSettle();
      expect(find.textContaining('Ничего не найдено'), findsOneWidget);
      // Escape closes it, Ctrl+K opens it again.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DocSearchPanel), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(DocSearchPanel), findsOneWidget);
      // The field has the focus already: typing needs no click.
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(find.byType(TextField), 'установка docker');
      await tester.pumpAndSettle();
      final row = find.bySemanticsLabel(RegExp('Установка Docker'));
      expect(row, findsWidgets);
      // Down and Up move the lit hit, Enter opens it.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(find.byType(DocSearchPanel), findsNothing);
      expect(find.bySemanticsLabel('Назад'), findsOneWidget);
      expect(find.text('Установка Docker и Compose'), findsWidgets);
      String? doc() =>
          GoRouterState.of(tester.element(find.byType(DocsPage)))
              .uri
              .queryParameters['doc'];
      expect(doc(), isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: Ctrl+F finds in the open article', (tester) async {
      await openDocs(tester, const Size(1200, 800));
      expect(find.byType(DocFindBar), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(DocFindBar), findsOneWidget);
      final sectionsBeforeTyping = tester.widget(docsSections);
      // The field has the focus already: typing needs no click.
      expect(tester.testTextInput.isVisible, isTrue);
      tester.testTextInput.enterText('инстанс');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'инстанс');
      await tester.pumpAndSettle();
      final counter = find.textContaining(RegExp(r'^\d+/\d+$'));
      expect(counter, findsOneWidget);
      expect(tester.widget(docsSections), same(sectionsBeforeTyping));
      String shown() => (tester.widget(counter) as Text).data!;
      expect(shown(), startsWith('1/'));
      final total = int.parse(shown().split('/').last);
      expect(total, greaterThan(1));
      // Enter steps to the next match, Shift+Enter to the one before.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(shown(), '2/$total');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(shown(), '1/$total');
      await tester.enterText(find.byType(TextField), 'zzzqqq');
      await tester.pumpAndSettle();
      expect(find.text('0/0'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DocFindBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: documentation follows the account language', (
      tester,
    ) async {
      const path = 'guide/article';
      final model = await start(
        tester,
        withTips: {
          'docs/ru/$path.md': '# Настройка\n\n## Подготовка\n\nОписание.',
          'docs/en/$path.md': '# Setup\n\n## Preparation\n\nDescription.',
        },
      );
      model.vault.docsLanguage = 'en';
      final router = GoRouter.of(
        tester.element(find.byType(NetworkSearchPage)),
      );
      final originalAnchor = slugOf('Подготовка');
      router.go(docsAddress(doc: path, anchor: originalAnchor));
      await settle(tester);
      expect(find.text('Настройка'), findsOneWidget);
      expect(find.bySemanticsLabel('Язык документации'), findsNothing);
      expect(router.state.uri.queryParameters['anchor'], originalAnchor);

      router.push('/people');
      await settle(tester);
      await model.setLanguage('en');
      await settle(tester);
      expect(router.state.uri.path, '/people');
      router.pop();
      await settle(tester);
      expect(find.text('Setup'), findsOneWidget);
      expect(find.bySemanticsLabel('Documentation language'), findsNothing);
      expect(router.state.uri.queryParameters, {'doc': path});

      await model.setLanguage('ru');
      await settle(tester);
      expect(find.text('Настройка'), findsOneWidget);
      expect(router.state.uri.queryParameters, {'doc': path});
      expect(tester.takeException(), isNull);
    });

    for (final width in [320.0, 420.0, 960.0, 1920.0]) {
      testWidgets('Library: article controls have room at width $width', (
        tester,
      ) async {
        await openDocs(tester, Size(width, 800));
        void check() {
          final copy = tester.getRect(
            find.bySemanticsLabel('Скопировать ссылку на статью'),
          );
          final title = tester.getRect(
            find.byKey(const ValueKey('docs-article-title')),
          );
          final source = tester.getRect(
            find.bySemanticsLabel('Открыть исходник Markdown'),
          );
          final article = tester.getRect(docsArticle);
          expect(copy.width, greaterThanOrEqualTo(44));
          expect(copy.height, greaterThanOrEqualTo(44));
          expect(copy.right, lessThanOrEqualTo(title.left));
          expect(article.contains(source.center), isTrue);
          expect(article.contains(copy.center), isTrue);
          expect(copy.overlaps(source), isFalse);
          expect(find.bySemanticsLabel('Язык документации'), findsNothing);
          expect(tester.takeException(), isNull);
        }

        check();
        // Navigating to another article adds Back beside the same controls.
        await tester.tap(find.bySemanticsLabel('Поиск'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'docker');
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .descendant(
                of: find.byType(DocSearchPanel),
                matching: find.bySemanticsLabel(RegExp('Docker')),
              )
              .first,
        );
        await settle(tester);
        final back = find.bySemanticsLabel('Назад');
        final backIcon = tester.widget<SvgPicture>(
          find.descendant(of: back, matching: find.byType(SvgPicture)),
        );
        expect(
          (backIcon.bytesLoader as SvgAssetLoader).assetName,
          'assets/icons/actions/back.svg',
        );
        check();
        await tester.tap(find.bySemanticsLabel('В федерацию'));
        await settle(tester);
        expect(find.byType(DocsPage), findsNothing);
        expect(find.byType(NetworkSearchPage), findsOneWidget);
      });
    }

    testWidgets('Library: search on a phone opens from the bar', (
      tester,
    ) async {
      await openDocs(tester, const Size(420, 800));
      await tester.tap(find.bySemanticsLabel('Поиск'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'docker');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('Docker')).first);
      await settle(tester);
      expect(find.byType(DocSearchPanel), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: the address follows the open article', (
      tester,
    ) async {
      await start(tester);
      await tester.tap(find.text('Документация'));
      await settle(tester);
      String? doc() =>
          GoRouterState.of(tester.element(find.byType(DocsPage)))
              .uri
              .queryParameters['doc'];
      await scrollToSection(tester, 'Docker');
      await tester.tap(find.text('Docker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Установка Docker и Compose'));
      await settle(tester);
      expect(doc(), 'deployment/docker/install-docker');
      // Back keeps the screen and moves the address with it.
      await tester.tap(find.bySemanticsLabel('Назад'));
      await settle(tester);
      expect(find.text('О проекте Pepeunit'), findsOneWidget);
      expect(find.byType(DocsPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Library: the file mark opens the article source in a browser',
      (tester) async {
        final opened = <Uri>[];
        final files = MemoryKeyFilePort();
        final model = await start(
          tester,
          withTips: {
            'docs/ru/guide/article.md': '# Статья\n',
            'docs/en/guide/article.md': '# Article\n',
          },
          files: files,
          openLink: (uri) async => opened.add(uri),
        );
        GoRouter.of(tester.element(find.byType(NetworkSearchPage)))
            .go('/library/docs?doc=guide%2Farticle');
        await tester.pumpAndSettle();
        expect(find.text('.md'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Открыть исходник Markdown'));
        await tester.pumpAndSettle();
        final link = opened.single;
        expect(link.scheme, 'https');
        expect(link.host, isNotEmpty);
        expect(link.path, '/library/docs');
        expect(link.queryParameters, {
          'doc': 'guide/article',
          'raw': 'md',
          'lang': 'ru',
        });

        await model.setLanguage('en');
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Open Markdown source'));
        await tester.pumpAndSettle();
        expect(opened, [
          link,
          link.replace(
            queryParameters: {...link.queryParameters, 'lang': 'en'},
          ),
        ]);
        expect(files.saved, isNull);
        expect(find.byType(DocsPage), findsOneWidget);
      },
    );

    testWidgets('Library: title and heading marks copy their own links', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await start(tester);
      await tester.tap(find.text('Документация'));
      await settle(tester);
      await scrollToSection(tester, 'Конфигурации Nginx');
      await tester.tap(find.text('Конфигурации Nginx'));
      await settle(tester);
      final titleMark = find.bySemanticsLabel('Скопировать ссылку на статью');
      expect(
        find.ancestor(of: titleMark, matching: find.byType(CopyLinkMark)),
        findsOneWidget,
      );
      await tester.tap(titleMark);
      await tester.pump();
      final articleLink = Uri.parse(copied!);
      expect(articleLink.hasScheme, isTrue);
      expect(articleLink.host, isNotEmpty);
      expect(articleLink.path, '/library/docs');
      expect(articleLink.queryParameters, {'doc': 'deployment/nginx'});

      const anchor = 'nginx-reverse-proxy';
      final view = tester.widget<MdView>(find.byType(MdView));
      expect(view.controller!.jump(anchor), isTrue);
      await tester.pumpAndSettle();
      final headingMark = find.byWidgetPredicate(
        (widget) =>
            widget is CopyLinkMark &&
            Uri.parse(widget.link()).queryParameters['anchor'] == anchor,
      );
      await tester.ensureVisible(headingMark);
      await tester.pump();
      await tester.tap(headingMark);
      await tester.pump();
      final headingLink = Uri.parse(copied!);
      expect(
        headingLink,
        articleLink.replace(
          queryParameters: {...articleLink.queryParameters, 'anchor': anchor},
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final router = GoRouter.of(tester.element(find.byType(DocsPage)));
      router.go('/');
      await tester.pumpAndSettle();
      router.go('${headingLink.path}?${headingLink.query}');
      await settle(tester);
      final heading = find.text('Nginx Reverse Proxy', findRichText: true);
      expect(
        tester.getRect(heading).top,
        lessThan(tester.getRect(docsArticle).top + 140),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Library: on a phone the article has room and the tree nests rows',
      (tester) async {
        await openDocs(tester, const Size(420, 800));
        final inText = find.descendant(
          of: find.byType(MdView),
          matching: find.byType(RichText),
        );
        expect(tester.getTopLeft(inText.first).dx, greaterThanOrEqualTo(16));
        expect(
          tester.getTopRight(inText.first).dx,
          lessThanOrEqualTo(420 - 16),
        );
        await tester.tap(find.bySemanticsLabel('Разделы'));
        await tester.pumpAndSettle();
        Finder row(String title) => find.ancestor(
          of: find.descendant(of: docsSections, matching: find.text(title)),
          matching: find.byType(TextButton),
        );
        String iconOf(Finder item) {
          final svg = tester.widget<SvgPicture>(
            find.descendant(of: item, matching: find.byType(SvgPicture)),
          );
          return (svg.bytesLoader as SvgAssetLoader).assetName;
        }

        final parent = row('Пользователю');
        final first = row('Начало работы');
        final next = row('Аккаунт');
        final folder = row('Unit');
        final leaf = row('Создание Unit');
        expect(
          tester.getTopLeft(first).dx - tester.getTopLeft(parent).dx,
          greaterThanOrEqualTo(20),
        );
        expect(tester.getSize(first).height, inInclusiveRange(38, 42));
        expect(
          tester.getTopLeft(next).dy - tester.getTopLeft(first).dy,
          lessThan(44),
        );
        expect(iconOf(parent), endsWith('/folder_open.svg'));
        expect(iconOf(first), endsWith('/file.svg'));
        expect(iconOf(folder), endsWith('/folder.svg'));
        expect(leaf, findsNothing);
        await tester.tap(folder);
        await tester.pumpAndSettle();
        expect(iconOf(folder), endsWith('/folder_open.svg'));
        expect(iconOf(leaf), endsWith('/file.svg'));
        expect(
          tester.getTopLeft(leaf).dx - tester.getTopLeft(folder).dx,
          greaterThanOrEqualTo(20),
        );
        await tester.tap(folder);
        await tester.pumpAndSettle();
        expect(leaf, findsNothing);
        expect(iconOf(folder), endsWith('/folder.svg'));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Library: a nested English article stays selected on resize', (
      tester,
    ) async {
      final model = await start(tester);
      await model.setLanguage('en');
      await settle(tester);
      final router = GoRouter.of(
        tester.element(find.byType(NetworkSearchPage)),
      );
      tester.view.physicalSize = const Size(320, 740);
      router.go('/library/docs');
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Sections'));
      await tester.pumpAndSettle();
      Finder section(String title) =>
          find.descendant(of: docsSections, matching: find.text(title));
      await tester.tap(section('Unit'));
      await tester.pumpAndSettle();
      await scrollToSection(tester, 'Running a Unit on a device');
      final device = section('Running a Unit on a device');
      await tester.tap(device);
      await settle(tester);
      expect(docsSections, findsNothing);
      expect(
        router.state.uri.queryParameters['doc'],
        'user/unit/create-physic-unit',
      );

      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();
      expect(device.hitTestable(), findsOneWidget);
      expect(
        tester.getSemantics(device).flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: opening a deep link reveals its row in the tree', (
      tester,
    ) async {
      await start(tester);
      final router = GoRouter.of(
        tester.element(find.byType(NetworkSearchPage)),
      );
      router.go(
        '/library/docs?doc=development-pepeunit%2Fmechanics%2Ffederation',
      );
      await settle(tester);
      final row = find.descendant(
        of: docsSections,
        matching: find.text('Федерация инстансов'),
      );
      expect(row.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: a link in an article leads to its row', (
      tester,
    ) async {
      await start(tester);
      await tester.tap(find.text('Документация'));
      await settle(tester);
      // The monitoring article links to Prometheus, which sits in a folded
      // group: following the link unfolds it.
      await scrollToSection(tester, 'Мониторинг');
      await tester.tap(find.text('Мониторинг'));
      await settle(tester);
      expect(find.text('Зависимости'), findsOneWidget);
      expect(find.text('PostgreSQL'), findsNothing);
      TapGestureRecognizer? link;
      void walk(InlineSpan span) {
        if (span is TextSpan) {
          if (span.recognizer is TapGestureRecognizer &&
              span.toPlainText() == 'Prometheus') {
            link = span.recognizer as TapGestureRecognizer;
          }
          span.children?.forEach(walk);
        }
      }

      for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
        walk(rich.text);
      }
      link!.onTap!();
      await tester.pumpAndSettle();
      expect(find.text('PostgreSQL'), findsOneWidget);
      expect(find.bySemanticsLabel('Назад'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: on a narrow screen the sidebar opens over the text', (
      tester,
    ) async {
      await openDocs(tester, const Size(500, 800));
      expect(find.text('Конфигурации Nginx'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Разделы'));
      await tester.pumpAndSettle();
      await scrollToSection(tester, 'Мониторинг');
      expect(find.text('Конфигурации Nginx'), findsOneWidget);
      await tester.tap(find.text('Мониторинг'));
      await settle(tester);
      // A pick closes the sidebar again.
      expect(find.text('Конфигурации Nginx'), findsNothing);
      expect(find.bySemanticsLabel('Назад'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: about has the version, license and project links', (
      tester,
    ) async {
      final launches = <MethodCall>[];
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        launches.add(call);
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await start(tester);
      await tester.tap(find.text('О приложении'));
      await tester.pumpAndSettle();
      expect(find.byType(LibraryModal), findsNothing);
      final portrait = find.byType(DetailPortrait);
      final version = find.descendant(
        of: portrait,
        matching: find.text(clientVersion),
      );
      final license = find.descendant(
        of: portrait,
        matching: find.text('Лицензия AGPL-3.0'),
      );
      expect(version, findsOneWidget);
      expect(license, findsOneWidget);
      expect(
        tester.getTopLeft(license).dy,
        greaterThan(tester.getBottomLeft(version).dy),
      );
      final image = find.descendant(of: portrait, matching: find.byType(Image));
      expect(tester.getSize(image), const Size(192, 192));
      final sections = find.byType(DetailSection);
      expect(sections, findsNWidgets(5));
      expect(
        tester.getTopRight(portrait).dx,
        lessThan(tester.getTopLeft(sections.first).dx),
      );
      expect(find.text('Проверить обновления'), findsOneWidget);
      expect(find.text('Нативные приложения'), findsOneWidget);
      expect(
        find.descendant(of: sections, matching: find.text('Репозитории')),
        findsOneWidget,
      );
      expect(find.text('Сообщества'), findsOneWidget);
      expect(find.text('Поддержать проект'), findsOneWidget);

      await tester.tap(license);
      await tester.pump();
      expect(
        launches.single.arguments['url'],
        'https://github.com/w7a8n1y4a/pepeunit/blob/master/LICENSE',
      );
      launches.clear();

      const apps = {
        'Android': 'pepeunit-$clientVersion-android-arm64-v8a.apk',
        'Linux': 'pepeunit-$clientVersion-linux-amd64.tar.gz',
        'Windows': 'pepeunit-$clientVersion-windows-amd64.zip',
      };
      for (final app in apps.entries) {
        final download = find.text(app.key);
        await tester.ensureVisible(download);
        await tester.pumpAndSettle();
        await tester.tap(download);
        await tester.pump();
      }
      expect(
        [for (final call in launches) call.arguments['url']],
        [
          for (final file in apps.values)
            if (file.endsWith('-windows-amd64.zip'))
              'https://git.pepemoss.com/api/v4/projects/212/packages/generic/'
                  'pepeunit-client/$clientVersion/$file'
            else
              'https://git.pepemoss.com/api/v4/projects/212/releases/'
                  '$clientVersion/downloads/$file',
        ],
      );
      launches.clear();
      const urls = {
        'GitLab': 'https://git.pepemoss.com/pepe/pepeunit/pepeunit',
        'GitHub': 'https://github.com/w7a8n1y4a/pepeunit',
        'Discord': 'https://discord.gg/bTAF2mxzuN',
        'Telegram': 'https://t.me/pepeunit',
        'YouTube': 'https://www.youtube.com/@pepeunit',
      };
      for (final link in urls.entries) {
        final social = find.text(link.key);
        await tester.ensureVisible(social);
        await tester.pumpAndSettle();
        await tester.tap(social);
        await tester.pump();
      }
      expect([
        for (final call in launches) call.arguments['url'],
      ], urls.values.toList());
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: check updates shows the notes and downloads', (
      tester,
    ) async {
      const package = 'pepeunit-9.9.9-android-arm64-v8a.apk';
      const download = 'https://dl.test/$package';
      final files = MemoryKeyFilePort();
      final requests = <String>[];
      final client = MockClient((request) async {
        final url = request.url.toString();
        requests.add(url);
        if (url.startsWith('https://api.github.com/')) {
          return http.Response(
            jsonEncode([
              {
                'tag_name': '9.9.9',
                'assets': [
                  {
                    'name': 'UPGRADE.md',
                    'browser_download_url': 'https://dl.test/UPGRADE.md',
                  },
                  {'name': package, 'browser_download_url': download},
                ],
              },
            ]),
            200,
          );
        }
        if (url == 'https://dl.test/UPGRADE.md') {
          return http.Response.bytes(
            utf8.encode('# Новое\n\nДобавили чудо.'),
            200,
          );
        }
        return http.Response.bytes([7, 7], 200);
      });
      await start(tester, files: files, client: client);
      await tester.tap(find.text('О приложении'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Проверить обновления'));
      await tester.pumpAndSettle();

      expect(find.byType(AboutText), findsOneWidget);
      expect(find.textContaining('Добавили чудо'), findsOneWidget);
      await tester.tap(find.text('Обновиться до 9.9.9'));
      await tester.pumpAndSettle();
      expect(requests.last, download);
      expect(files.savedName, package);
      expect(files.saved, [7, 7]);
      expect(find.textContaining('Файл сохранён'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: check updates says when the client is current', (
      tester,
    ) async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode([
            {'tag_name': clientVersion, 'assets': []},
          ]),
          200,
        );
      });
      await start(tester, client: client);
      await tester.tap(find.text('О приложении'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Проверить обновления'));
      await tester.pumpAndSettle();
      expect(find.byType(AboutText), findsNothing);
      expect(
        find.textContaining('Установлена последняя версия'),
        findsOneWidget,
      );
      expect(find.text('Обновиться до $clientVersion'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: check updates shows an error when no host answers', (
      tester,
    ) async {
      final client = MockClient((request) async => http.Response('no', 500));
      await start(tester, client: client);
      await tester.tap(find.text('О приложении'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Проверить обновления'));
      await tester.pumpAndSettle();
      expect(find.byType(LibraryModal), findsNothing);
      expect(find.text('Не удалось проверить обновления'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Library: support copies addresses, shows rules and saves CSV',
      (tester) async {
        const bitcoin = 'bc1q537kletr80tg9s3cc47920cd5qcef0dwly08qr';
        const ethereum = '0xF7BF1e2C10c562679A88DB8DC73b67cc8469Ca19';
        final files = MemoryKeyFilePort();
        late http.Request reportRequest;
        final client = MockClient((request) async {
          reportRequest = request;
          return http.Response.bytes([0, 1, 2], 200);
        });
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await start(tester, files: files, client: client);
        await tester.tap(find.text('О приложении'));
        await tester.pumpAndSettle();

        expect(find.text(bitcoin), findsOneWidget);
        expect(find.text(ethereum), findsOneWidget);
        final copy = find.bySemanticsLabel('Скопировать');
        await tester.ensureVisible(copy.first);
        await tester.tap(copy.first);
        await tester.pump();
        expect(copied, bitcoin);
        await tester.ensureVisible(copy.last);
        await tester.tap(copy.last);
        await tester.pump();
        expect(copied, ethereum);

        final rules = find.text('Правила расходов').first;
        await tester.ensureVisible(rules);
        await tester.tap(rules);
        await tester.pumpAndSettle();
        final rulesText = find.byType(MdView);
        expect(rulesText, findsOneWidget);
        expect(
          find.descendant(of: rulesText, matching: find.byType(Scrollable)),
          findsNothing,
        );
        final lastRule = find.textContaining('В голосовании всегда');
        await tester.ensureVisible(lastRule);
        await tester.pumpAndSettle();
        expect(lastRule.hitTestable(), findsOneWidget);
        await tester.ensureVisible(rules);
        await tester.tap(rules);
        await tester.pumpAndSettle();
        expect(rulesText, findsNothing);

        final report = find.text('Скачать отчёт CSV');
        await tester.ensureVisible(report);
        await tester.tap(report);
        await tester.pumpAndSettle();
        expect(
          reportRequest.url.toString(),
          'https://minio.pepemoss.com/public-data/csv/detail.csv',
        );
        expect(files.savedName, 'detail.csv');
        expect(files.saved, [0, 1, 2]);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the support address opens directly on a phone', (
      tester,
    ) async {
      await start(tester);
      final router = GoRouter.of(
        tester.element(find.byType(NetworkSearchPage)),
      );
      tester.view.physicalSize = const Size(320, 800);
      router.go('/library/about/support');
      await tester.pumpAndSettle();

      expect(router.state.uri.queryParameters['section'], 'support');
      expect(find.text('Скачать отчёт CSV').hitTestable(), findsOneWidget);
      expect(find.text('Bitcoin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Library: tools hold the generator', (tester) async {
      await start(tester, targetUrl: devInstanceUrl);
      await tester.tap(find.text('Инструменты'));
      await tester.pumpAndSettle();
      expect(find.text('Генератор README'), findsOneWidget);
      expect(find.text('Проверка манифеста'), findsOneWidget);
      expect(find.text('Дерево 6 путей'), findsNothing);
      // Without a sign-in the generator opens no file dialog.
      await tester.tap(find.text('Выбрать unit.yml').first);
      await tester.pumpAndSettle();
      expect(find.text('Скопировать'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a middle click on an action does not open a tip', (
      tester,
    ) async {
      await start(tester, withTips: tips);
      final cell = tester.getCenter(find.text('О приложении'));
      final middle = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kMiddleMouseButton,
      );
      await middle.down(cell);
      await middle.up();
      await settle(tester);
      expect(find.byType(TipModal), findsNothing);
      expect(find.text('Аккаунт'), findsOneWidget);
    });

    testWidgets('a tip is a small card with no source switch', (tester) async {
      await start(tester, withTips: tips);
      await tester.longPress(find.text('О приложении'));
      await settle(tester);
      final card = tester.getSize(find.byType(TipModal));
      final frame = tester.getSize(
        find.descendant(
          of: find.byType(TipModal),
          matching: find.byType(BevelFrame),
        ),
      );
      final extent = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(TipModal),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .maxScrollExtent;
      // The card is as tall as the text: nothing to scroll.
      expect(extent, 0);
      expect(frame.height, lessThan(card.height * 0.6));
      expect(frame.width, lessThan(card.width));
      expect(find.bySemanticsLabel('Исходник'), findsNothing);
      expect(find.bySemanticsLabel('Рендер'), findsNothing);
      expect(find.bySemanticsLabel('Скопировать'), findsNothing);
      expect(find.bySemanticsLabel('Закрыть'), findsOneWidget);
    });

    testWidgets('a cursor resting on a cell opens nothing', (tester) async {
      await start(tester, withTips: tips);
      final cell = tester.getCenter(find.text('Добавить инстанс'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(cell);
      await tester.pump(const Duration(seconds: 1));
      await mouse.moveTo(cell + const Offset(2, 2));
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.byType(TipModal), findsNothing);
      await mouse.removePointer();
    });

    testWidgets('a long press of the mouse opens the tip, not the cell', (
      tester,
    ) async {
      await start(tester, withTips: tips);
      final cell = tester.getCenter(find.text('О приложении'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(cell);
      await tester.pump(const Duration(seconds: 1));
      await mouse.up();
      await settle(tester);
      expect(find.byType(TipModal), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Закрыть'));
      await settle(tester);
      expect(find.text('Аккаунт'), findsOneWidget);
    });

    testWidgets('a long touch opens the tip and does not open the cell', (
      tester,
    ) async {
      await start(tester, withTips: tips);
      await tester.longPress(find.text('О приложении'));
      await settle(tester);
      expect(find.byType(TipModal), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Закрыть'));
      await settle(tester);
      expect(find.text('Аккаунт'), findsOneWidget);
    });

    testWidgets('the shared Back tip opens on the login screen', (
      tester,
    ) async {
      await start(tester, withTips: tips);
      final context = tester.element(find.byType(NetworkSearchPage));
      GoRouter.of(context).go('/people/login');
      await tester.pumpAndSettle();
      await tester.longPress(find.bySemanticsLabel('Назад'));
      await settle(tester);
      expect(find.textContaining('Подсказка возврата'), findsOneWidget);
    });

    testWidgets('a tip is found for a screen that was opened by a push', (
      tester,
    ) async {
      await start(
        tester,
        withTips: {
          ...tips,
          'tooltip/ru/library.about.updates.md': 'Подсказка обновления.',
        },
      );
      final context = tester.element(find.byType(NetworkSearchPage));
      GoRouter.of(context).push('/library/about');
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Проверить обновления'));
      await settle(tester);
      expect(find.textContaining('Подсказка обновления'), findsOneWidget);
    });

    testWidgets('a cell with no tip does nothing on a click of the wheel', (
      tester,
    ) async {
      await start(tester, withTips: const {});
      final cell = tester.getCenter(find.text('О приложении'));
      final middle = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kMiddleMouseButton,
      );
      await middle.down(cell);
      await middle.up();
      await settle(tester);
      expect(find.byType(TipModal), findsNothing);
    });
  });

  group('library modal', () {
    Future<AppModel> open(
      WidgetTester tester, {
      required String source,
      DocsTree? docs,
      String? path,
    }) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = AppModel(store: MemoryVaultStore());
      await model.load();
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: MaterialApp(
            home: Scaffold(
              body: LibraryModal(
                title: 'Статья',
                color: Colors.green,
                source: source,
                docs: docs,
                path: path,
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return model;
    }

    testWidgets('render and source switch, and the choice is kept', (
      tester,
    ) async {
      final model = await open(
        tester,
        source: '# Заголовок\n\nТекст **жирный**.\n',
      );
      expect(find.byType(MdView), findsOneWidget);
      // The modal frame has cut corners.
      expect(find.byType(BevelFrame), findsWidgets);
      expect(model.vault.libraryRaw, isFalse);
      await tester.tap(find.text('Исходник'));
      await tester.pumpAndSettle();
      expect(find.byType(MdView), findsNothing);
      expect(model.vault.libraryRaw, isTrue);
      // Raw is numbered code: the source line is there with its number.
      expect(find.text('1'), findsOneWidget);
      expect(find.text('# Заголовок'), findsOneWidget);
      await tester.tap(find.text('Рендер'));
      await tester.pumpAndSettle();
      expect(find.byType(MdView), findsOneWidget);
      expect(model.vault.libraryRaw, isFalse);
    });

    testWidgets('a link to an article opens it in place, Back returns', (
      tester,
    ) async {
      final tree = _tree({
        'docs/ru/a/one.md':
            '# Первая\n\nЕщё [вторая](/a/two) и [там](two#часть).\n',
        'docs/ru/a/two.md': '# Вторая\n\n## Часть\n\nКонец\n',
      });
      await open(
        tester,
        source: '# Старт\n\n[первая](/a/one) и [определение](/missing#unit)\n',
        docs: tree,
      );
      TapGestureRecognizer? linkOf(String label) {
        TapGestureRecognizer? found;
        void walk(InlineSpan span) {
          if (span is TextSpan) {
            if (span.recognizer is TapGestureRecognizer &&
                span.toPlainText() == label) {
              found = span.recognizer as TapGestureRecognizer;
            }
            span.children?.forEach(walk);
          }
        }

        for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
          walk(rich.text);
        }
        return found;
      }

      expect(linkOf('определение'), isNull, reason: 'no page, so a plain term');
      linkOf('первая')!.onTap!();
      await tester.pumpAndSettle();
      expect(find.text('Первая'), findsWidgets);
      expect(find.bySemanticsLabel('Назад'), findsOneWidget);
      linkOf('вторая')!.onTap!();
      await tester.pumpAndSettle();
      expect(find.text('Конец'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Назад'));
      await tester.pumpAndSettle();
      expect(find.text('Ещё '), findsNothing);
      await tester.tap(find.bySemanticsLabel('Назад'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Назад'), findsNothing);
      expect(find.text('Старт'), findsWidgets);
    });

    testWidgets('the first heading is the title and is drawn once', (
      tester,
    ) async {
      await open(tester, source: '# Из текста\n\nАбзац.\n\n## Раздел\n');
      // The frame shows the title of the text, not the one it was given, and
      // the text does not repeat it.
      expect(find.text('Из текста'), findsOneWidget);
      expect(find.text('Статья'), findsNothing);
      expect(find.text('Абзац.'), findsOneWidget);
      expect(find.text('Раздел'), findsOneWidget);
    });

    testWidgets('a text with no heading keeps the given title', (tester) async {
      await open(tester, source: 'Просто абзац.\n');
      expect(find.text('Статья'), findsOneWidget);
    });

    testWidgets(
      'firmware Markdown images have beveled corners and still zoom',
      (tester) async {
        const url = 'https://example.test/diagram.png';
        const source = '![Diagram]($url)';
        const provider = NetworkImage(url);
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(Colors.white, BlendMode.src);
        final picture = recorder.endRecording();
        final image = picture.toImageSync(80, 50);
        picture.dispose();
        final cache = PaintingBinding.instance.imageCache;
        cache.putIfAbsent(
          provider,
          () => OneFrameImageStreamCompleter(
            SynchronousFuture(ImageInfo(image: image)),
          ),
        );
        addTearDown(() => cache.evict(provider));

        final model = AppModel(store: MemoryVaultStore());
        addTearDown(model.dispose);
        Widget view(Widget body) => AppScope(
          model: model,
          child: MaterialApp(home: Scaffold(body: body)),
        );
        final imageClip = find.byWidgetPredicate(
          (widget) =>
              widget is ClipPath &&
              widget.clipper is ShapeBorderClipper &&
              (widget.clipper as ShapeBorderClipper).shape
                  is BeveledRectangleBorder,
        );
        await tester.pumpWidget(view(const FirmwareMarkdown(source: source)));
        await tester.pumpAndSettle();
        expect(
          tester.widget<MdView>(find.byType(MdView)).accent,
          const Color(0xFF89C9FF),
        );
        expect(imageClip, findsOneWidget);
        expect(tester.getSize(imageClip), const Size(80, 50));
        await tester.tap(imageClip);
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.byType(RawImage), findsNWidgets(2));
        await tester.tap(find.byType(InteractiveViewer));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          view(
            MdView(
              doc: parseMarkdown(source),
              font: 16,
              accent: Colors.blue,
              canOpen: (_) => false,
              onOpen: (_) {},
              inline: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(RawImage), findsOneWidget);
        expect(imageClip, findsNothing);
      },
    );

    testWidgets('a link scrolls to the heading of another article', (
      tester,
    ) async {
      final filler = [for (var i = 0; i < 60; i++) 'Строка $i\n'].join('\n');
      final tree = _tree({
        'docs/ru/a/two.md':
            '# Вторая\n\n$filler\n## Файловой структуры\n\n$filler\n',
      });
      await open(
        tester,
        source: '# Старт\n\n[туда](/a/two#файловой-структуры)\n',
        docs: tree,
      );
      TapGestureRecognizer? found;
      void walk(InlineSpan span) {
        if (span is TextSpan) {
          if (span.recognizer is TapGestureRecognizer &&
              span.toPlainText() == 'туда') {
            found = span.recognizer as TapGestureRecognizer;
          }
          span.children?.forEach(walk);
        }
      }

      for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
        walk(rich.text);
      }
      found!.onTap!();
      await tester.pumpAndSettle();
      // The text is longer than the view; the section is brought to its top.
      expect(
        tester.getTopLeft(find.text('Файловой структуры')).dy,
        lessThan(300),
      );
    });

    testWidgets('a tap on a link to a heading of the same text scrolls to it', (
      tester,
    ) async {
      final filler = [for (var i = 0; i < 60; i++) 'Строка $i\n'].join('\n');
      final source =
          '# Статья\n\n:::tip\n1. [Один](/a/one#первый-раздел)\n:::\n\n'
          '$filler\n## Первый раздел\n\n$filler\n';
      final tree = _tree({'docs/ru/a/one.md': source});
      await open(tester, source: source, docs: tree, path: 'a/one');
      // The link is the first word of its line, so its corner is on it.
      await tester.tapAt(
        tester.getTopLeft(find.text('Один', findRichText: true)) +
            const Offset(6, 6),
      );
      await tester.pumpAndSettle();
      // Same text, so no second page and no Back; the heading is at the top.
      expect(find.text('Назад'), findsNothing);
      expect(tester.getTopLeft(find.text('Первый раздел')).dy, lessThan(300));
    });

    testWidgets('a find counts the matches and scrolls to the current', (
      tester,
    ) async {
      final filler = [for (var i = 0; i < 80; i++) 'Строка $i\n'].join('\n');
      var count = -1;
      final doc = parseMarkdown(
        '$filler\n## Конец\n\nредкое слово и Редкое.\n',
      );
      Widget view(MdFind? find) => MaterialApp(
        home: Scaffold(
          body: MdView(
            doc: doc,
            font: 16,
            accent: const Color(0xFF00BCD4),
            canOpen: (_) => false,
            onOpen: (_) {},
            find: find,
            onFound: (n) => count = n,
          ),
        ),
      );
      await tester.pumpWidget(view(null));
      await tester.pumpAndSettle();
      expect(count, 0);
      expect(find.textContaining('редкое', findRichText: true), findsNothing);
      // Two matches at the very end: the view comes down to the first.
      await tester.pumpWidget(view(const MdFind('редкое', 0)));
      await tester.pumpAndSettle();
      expect(count, 2);
      expect(find.textContaining('слово', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
      // No match, no count.
      await tester.pumpWidget(view(const MdFind('нету', 0)));
      await tester.pumpAndSettle();
      expect(count, 0);
    });

    testWidgets(
      'article find counts distant matches before building their rows',
      (tester) async {
        final filler = [for (var i = 0; i < 180; i++) '[Ссылка $i](/guide/$i)']
            .join('\n\n');
        final doc = parseMarkdown('''
Начало и **искомое** слово.

$filler

## Конец

| Поле | Результат |
| --- | --- |
| Таблица | `искомое` |

```text
искомое
```
''');
        var linksResolved = 0;
        var count = -1;
        final model = AppModel(store: MemoryVaultStore());
        addTearDown(model.dispose);
        bool canOpen(String _) {
          linksResolved++;
          return true;
        }

        Widget view(MdFind? match) => AppScope(
          model: model,
          child: MaterialApp(
            home: Scaffold(
              body: MdView(
                doc: doc,
                font: 16,
                accent: const Color(0xFF00BCD4),
                canOpen: canOpen,
                onOpen: (_) {},
                find: match,
                onFound: (found) => count = found,
              ),
            ),
          ),
        );

        await tester.pumpWidget(view(null));
        await tester.pumpAndSettle();
        final initialLinks = linksResolved;
        expect(initialLinks, inInclusiveRange(1, 80));
        expect(find.text('Таблица'), findsNothing);

        await tester.pumpWidget(view(const MdFind('Искомое', 0)));
        await tester.pumpAndSettle();
        expect(count, 2);
        expect(linksResolved, initialLinks);

        await tester.pumpWidget(view(const MdFind('Искомое', 1)));
        await tester.pumpAndSettle();
        final table = find.text('Таблица');
        final viewport = tester.getRect(find.byType(MdView));
        expect(table, findsOneWidget);
        expect(viewport.contains(tester.getCenter(table)), isTrue);

        await tester.pumpWidget(view(const MdFind('Искомое', 0)));
        await tester.pumpAndSettle();
        final beginning = find.textContaining('Начало и', findRichText: true);
        expect(beginning, findsOneWidget);
        expect(viewport.contains(tester.getCenter(beginning)), isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the wheel glides to where its notches add up', (tester) async {
      final filler = [for (var i = 0; i < 80; i++) 'Строка $i\n'].join('\n');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MdView(
              doc: parseMarkdown(filler),
              font: 16,
              accent: const Color(0xFF00BCD4),
              canOpen: (_) => false,
              onOpen: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      final center = tester.getCenter(find.byType(MdView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 50)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 50)));
      // Not there in the frame of the wheel; there when the glide ends.
      expect(scrollable.position.pixels, 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(scrollable.position.pixels, greaterThan(0));
      expect(scrollable.position.pixels, lessThan(100));
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, 100);
      // The mosaic rests while the text moves, and wakes when it is still.
      expect(MotionLoad.active, isTrue);
      await tester.pump(const Duration(milliseconds: 300));
      expect(MotionLoad.active, isFalse);
    });

    testWidgets('a long text has no contents word', (tester) async {
      final filler = [for (var i = 0; i < 60; i++) 'Строка $i\n'].join('\n');
      await open(
        tester,
        source: '# Один\n\n$filler\n## Два\n\n$filler\n## Три\n\nхвост\n',
      );
      expect(find.text('Оглавление'), findsNothing);
    });

    testWidgets('a table wider than the view scrolls sideways', (tester) async {
      final cells = List.filled(14, 'очень длинное содержимое ячейки');
      final row = cells.join(' | ');
      await open(
        tester,
        source:
            '${List.generate(14, (i) => 'К$i').join(' | ')}\n'
            '${List.filled(14, '--').join(' | ')}\n$row\n',
      );
      final sideways = find.descendant(
        of: find.byType(MdView),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is SingleChildScrollView &&
              widget.scrollDirection == Axis.horizontal,
        ),
      );
      expect(sideways, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('code blocks are numbered and a video is a preview', (
      tester,
    ) async {
      MdVideo? opened;
      final before = videoOpener;
      videoOpener = (video) => opened = video;
      addTearDown(() => videoOpener = before);
      await open(
        tester,
        source:
            '```python\nprint(1)\nprint(2)\n```\n\n'
            'https://www.youtube.com/watch?v=r1CpkXD_MJY\n',
      );
      expect(find.text('python'), findsOneWidget);
      // The numbers are one text, a line each.
      expect(find.text('1\n2'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Смотреть видео'));
      expect(opened?.id, 'r1CpkXD_MJY');
    });
  });
}
