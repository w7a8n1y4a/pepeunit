import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/library/screen_tree.dart';

/// Routes of `lib/main.dart` with the pattern of the route that holds each,
/// read from the source. A `GoRoute` opens with its `path:`, and the router
/// nests a child inside the `routes:` of its parent, so the parentheses tell
/// who holds whom.
Map<String, String?> routerPatterns(String source) {
  final opens = <int, String>{
    for (final match in RegExp(
      r"GoRoute\(\s*path:\s*'([^']*)'",
    ).allMatches(source))
      match.start + 'GoRoute'.length: match.group(1)!,
  };
  final stack = <String?>[];
  final found = <String, String?>{};
  for (var at = 0; at < source.length; at++) {
    final char = source[at];
    if (char == '(') {
      final path = opens[at];
      if (path == null) {
        stack.add(null);
        continue;
      }
      final parent = stack.whereType<String>().lastOrNull;
      final full = path.startsWith('/')
          ? path
          : '${parent == '/' ? '' : parent}/$path';
      found[full] = parent;
      stack.add(full);
    } else if (char == ')') {
      if (stack.isNotEmpty) stack.removeLast();
    }
  }
  return found;
}

void main() {
  final screens = [
    for (final node in screenTree)
      if (!node.isCell) node,
  ];
  final cells = [
    for (final node in screenTree)
      if (node.isCell) node,
  ];

  group('the registry of screens', () {
    final routes = routerPatterns(File('lib/main.dart').readAsStringSync())
      ..remove('/:section');

    test('has a row for every route of the router, and no other', () {
      final rows = {for (final node in screens) node.path};
      expect(routes.length, greaterThan(60));
      expect(rows.difference(routes.keys.toSet()), isEmpty);
      expect(routes.keys.toSet().difference(rows), isEmpty);
      final all = {for (final node in screenTree) node.path};
      expect(all.length, screenTree.length, reason: 'a path is listed twice');
    });

    test('puts a screen under the screen that holds its route', () {
      for (final entry in routes.entries) {
        final expected = entry.value ?? (entry.key == '/' ? null : '/');
        expect(screenMap.parentPath(entry.key), expected, reason: entry.key);
      }
    });

    test('names every row in both languages', () {
      for (final node in screenTree) {
        expect(node.ru.trim(), isNotEmpty, reason: node.path);
        expect(node.en.trim(), isNotEmpty, reason: node.path);
        expect(node.title('en'), node.en);
        expect(node.title('ru'), node.ru);
      }
    });

    test('a screen with a parameter does not open from its address', () {
      for (final node in screens) {
        if (node.params.isNotEmpty) {
          expect(node.open, isFalse, reason: node.path);
        }
      }
    });

    test('reads the sections and parameters from the address', () {
      final io = screenMap.node('/units/:uuid/io/:io')!;
      expect(io.section, 'units');
      expect(io.params, ['uuid', 'io']);
      expect(screenMap.root.section, isEmpty);
      expect(screenMap.root.params, isEmpty);
    });

    test('walks from the home screen down to a screen', () {
      final trail = screenMap.trail('/units/:uuid/io/:io/pipe');
      expect(
        [for (final node in trail) node.path],
        [
          '/',
          '/units',
          '/units/:uuid',
          '/units/:uuid/io',
          '/units/:uuid/io/:io',
          '/units/:uuid/io/:io/pipe',
        ],
      );
      expect(screenMap.trail('/nowhere'), isEmpty);
      expect(screenMap.parentPath('/'), isNull);
      expect(screenMap.parentPath('/library'), '/');
      expect(
        [
          for (final node in screenMap.childrenOf('/library'))
            if (!node.isCell) node.path,
        ],
        ['/library/about', '/library/tools', '/library/docs'],
      );
    });

    test('has the sections of the home menu under the home screen', () {
      final sections = [
        for (final node in screenMap.childrenOf('/'))
          if (!node.isCell &&
              node.path != '/background-only' &&
              node.path != '/search')
            node.section,
      ];
      expect(sections.toSet(), {
        'people',
        'units',
        'peers',
        'links',
        'registry',
        'dashboards',
        'alerts',
        'library',
      });
    });
  });

  group('the cells', () {
    test('every cell stands on a screen, under its own id', () {
      expect(cells.length, greaterThan(120));
      for (final cell in cells) {
        expect(cell.path, contains('#'), reason: cell.path);
        final screen = screenMap.node(cell.screenPath);
        expect(screen, isNotNull, reason: cell.path);
        expect(screen!.isCell, isFalse, reason: cell.path);
        expect(screenMap.parentPath(cell.path), cell.screenPath);
        expect(cell.open, isFalse, reason: cell.path);
        expect(cell.section, screen.section);
      }
      expect(screenMap.childrenOf('/units/new/updates').length, 3);
    });

    test('has a cell on the screens that are not only a list of cells', () {
      for (final path in [
        '/units/new',
        '/people/settings',
        '/peers/tune/:category',
      ]) {
        expect(
          screenMap.childrenOf(path).where((node) => node.isCell),
          isNotEmpty,
        );
      }
    });

    test('a row takes the tone and the need of the screen above it', () {
      expect(screenMap.toneOf('/units/:uuid/io/:io/pipe#clear'), 'danger');
      expect(screenMap.toneOf('/units/:uuid/io/:io/pipe#editor'), 'pipe');
      expect(screenMap.toneOf('/units/:uuid/io/:io/links'), 'link');
      expect(screenMap.toneOf('/library/about'), isNull);
      expect(screenMap.needOf('/library'), ScreenNeed.open);
      expect(screenMap.needOf('/peers/instance#telegram'), ScreenNeed.signedIn);
      expect(screenMap.needOf('/units/new#create'), ScreenNeed.signedIn);
      expect(
        screenMap.needOf('/units/:uuid/settings#save'),
        ScreenNeed.creator,
      );
      expect(
        screenMap.needOf('/peers/tune/:category#reboot'),
        ScreenNeed.owner,
      );
      expect(screenMap.needOf('/peers/tune/resources'), ScreenNeed.owner);
    });
  });
}
