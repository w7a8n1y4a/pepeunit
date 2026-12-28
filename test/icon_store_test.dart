import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/icon_disk.dart';
import 'package:pepeunit_client/api/icon_disk_io.dart' hide openIconDisk;
import 'package:pepeunit_client/api/icon_disk_open.dart';
import 'package:pepeunit_client/api/icon_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';

void main() {
  test('one icon load is shared, then served from memory', () async {
    final store = IconStore();
    var calls = 0;
    final gate = Future<void>.delayed(Duration.zero);
    Future<Uint8List> fetch() async {
      calls++;
      await gate;
      return Uint8List.fromList(const [9, 8, 7]);
    }

    final first = store.load(
      origin: 'https://unit.test',
      uuid: 'pic',
      fetch: fetch,
    );
    final second = store.load(
      origin: 'https://unit.test',
      uuid: 'pic',
      fetch: fetch,
    );
    expect(await first, await second);
    expect(calls, 1);
    await store.load(origin: 'https://unit.test', uuid: 'pic', fetch: fetch);
    expect(calls, 1);
    expect(store.peek(IconStore.keyOf('https://unit.test', 'pic'))?.length, 3);
  });

  test('a failed load is not cached', () async {
    final store = IconStore();
    var calls = 0;
    Future<Uint8List> fetch() async {
      calls++;
      throw StateError('down');
    }

    await expectLater(
      store.load(origin: 'https://unit.test', uuid: 'pic', fetch: fetch),
      throwsStateError,
    );
    await expectLater(
      store.load(origin: 'https://unit.test', uuid: 'pic', fetch: fetch),
      throwsStateError,
    );
    expect(calls, 2);
    expect(store.peek(IconStore.keyOf('https://unit.test', 'pic')), isNull);
  });

  test('disk satisfies the next load without a fetch', () async {
    final disk = _MemoryDisk();
    final store = IconStore(disk: disk);
    await store.remember(
      IconStore.keyOf('https://unit.test', 'pic'),
      Uint8List.fromList(const [4, 5]),
    );
    var calls = 0;
    final bytes = await IconStore(disk: disk).load(
      origin: 'https://unit.test',
      uuid: 'pic',
      fetch: () async {
        calls++;
        return Uint8List(0);
      },
    );
    expect(calls, 0);
    expect(bytes, Uint8List.fromList(const [4, 5]));
  });

  test('the test runner does not open the application directory', () async {
    expect(await openIconDisk(), isNull);
  });

  test('files round-trip and the oldest drop off past the cap', () async {
    final root = await Directory.systemTemp.createTemp('pepeunit-icons');
    try {
      final disk = FileIconDisk(root, cap: 2);
      await disk.write('https://unit.test/a', Uint8List.fromList(const [1]));
      final aged = File(
        '${root.path}${Platform.pathSeparator}${sha256.convert(utf8.encode('https://unit.test/a'))}',
      );
      await aged.setLastModified(DateTime.utc(2020));
      await disk.write('https://unit.test/b', Uint8List.fromList(const [2]));
      await disk.write('https://unit.test/c', Uint8List.fromList(const [3]));
      expect(await disk.read('https://unit.test/a'), isNull);
      expect(
        await disk.read('https://unit.test/b'),
        Uint8List.fromList(const [2]),
      );
      expect(
        await disk.read('https://unit.test/c'),
        Uint8List.fromList(const [3]),
      );
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('a page shares disk hits and overlapping downloads, evicting least recently used icons', () async {
    const origin = 'https://unit.test';
    final disk = _MemoryDisk();
    await disk.write('$origin/local', Uint8List.fromList([4]));
    final store = IconStore(disk: disk, capacity: 3);
    final gate = Completer<void>();
    final reads = <List<String>>[];
    Future<bool> page(List<String?> ids) => store.loadMany(
      origin: origin,
      uuids: ids,
      active: () => true,
      fetch: (batch) async {
        reads.add(batch);
        await gate.future;
        return {
          for (final id in batch) id: Uint8List.fromList([1]),
        };
      },
    );
    final first = page(['a', 'a', null, '', 'b', 'local']);
    final second = page(['b', 'local']);
    final third = store.load(
      origin: origin,
      uuid: 'a',
      fetch: () async => fail('duplicate'),
    );
    gate.complete();
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(await third, [1]);
    expect(reads, [
      ['a', 'b'],
    ]);
    expect(await page(['a', 'b', 'local']), isFalse);
    expect(store.peek('$origin/local'), [4]);
    await store.remember('$origin/c', Uint8List.fromList([2]));
    expect(
      store.memory.keys,
      unorderedEquals(['$origin/local', '$origin/b', '$origin/c']),
    );
    expect(store.peek('https://other.test/c'), isNull);
  });

  test(
    'the model requests 120 uncached icons in three authenticated batches',
    () async {
      final requests = <List<String>>[];
      final model = AppModel(
        store: MemoryVaultStore(),
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/v1/icons');
          expect(request.headers['x-auth-token'], 'jwt');
          expect(request.followRedirects, isFalse);
          final ids = request.url.queryParametersAll['uuids']!;
          requests.add(ids);
          return http.Response(
            jsonEncode({
              'icons': {
                for (final id in ids)
                  if (id != '119') id: id == '118' ? '!' : 'AQID',
                'unknown': 'Bw==',
              },
            }),
            200,
          );
        }),
      );
      addTearDown(model.dispose);
      model.vault.instances.add(
        InstanceRecord(
          url: 'https://unit.test$instancePath',
          token: 'jwt',
          active: true,
        ),
      );
      final ids = List.generate(120, (i) => '$i');
      await model.ensureIcons([...ids, '1', null, '']);
      expect(requests.map((batch) => batch.length), [50, 50, 20]);
      expect(requests.expand((batch) => batch), ids);
      expect(model.cachedIcon('25'), [1, 2, 3]);
      for (final id in ['118', '119', 'unknown']) {
        expect(model.cachedIcon(id), isNull);
      }
      await model.ensureIcons(ids.take(118));
      expect(requests, hasLength(3));
    },
  );

  test(
    'a new page takes over shared misses cancelled during the disk read',
    () async {
      final store = IconStore(disk: _MemoryDisk());
      var firstActive = true;
      final first = store.loadMany(
        origin: 'https://unit.test',
        uuids: ['a', 'b'],
        active: () => firstActive,
        fetch: (_) async => fail('stale credentials'),
      );
      final second = store.loadMany(
        origin: 'https://unit.test',
        uuids: ['a', 'c'],
        active: () => true,
        fetch: (ids) async => {
          for (final id in ids) id: Uint8List.fromList([1]),
        },
      );
      firstActive = false;
      expect(await first, isFalse);
      expect(await second, isTrue);
      expect(
        store.memory.keys,
        unorderedEquals(['https://unit.test/a', 'https://unit.test/c']),
      );
    },
  );

  test('inactive pages stop before network and can be retried', () async {
    final store = IconStore();
    var active = true;
    final task = store.loadMany(
      origin: 'https://unit.test',
      uuids: ['a', 'b'],
      active: () => active,
      fetch: (_) async => fail('inactive'),
    );
    active = false;
    expect(await task, isFalse);
    expect(
      await store.load(
        origin: 'https://unit.test',
        uuid: 'a',
        fetch: () async => Uint8List.fromList([8]),
      ),
      [8],
    );
  });

  test(
    'only an unsupported batch endpoint falls back to single requests',
    () async {
      final paths = <String>[];
      var status = 403;
      final api = PepeunitApi(
        'https://unit.test',
        client: MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path.endsWith('/icons')) {
            return http.Response('', status);
          }
          return http.Response.bytes([9], 200);
        }),
      );
      addTearDown(api.close);
      for (final code in [401, 403, 429, 500]) {
        status = code;
        await expectLater(
          api.readIcons('jwt', ['a', 'b']),
          throwsA(isA<ApiException>()),
        );
      }
      expect(paths, hasLength(4));
      paths.clear();
      status = 405;
      for (var i = 0; i < 2; i++) {
        final result = await api.readIcons('jwt', ['a', 'b']);
        expect(result['a'], [9]);
        expect(result['b'], [9]);
      }
      expect(paths, [
        '/api/v1/icons',
        for (var i = 0; i < 2; i++) ...['/api/v1/icons/a', '/api/v1/icons/b'],
      ]);
    },
  );

  test('a restarted model reads the icon from disk', () async {
    final disk = _MemoryDisk();
    final api = _IconApi();
    const url = 'https://unit.pepeunit.com$instancePath';

    Future<AppModel> open() async {
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        hostedUrl: () async => null,
        iconDisk: () async => disk,
      );
      await model.load();
      model.vault.instances.add(
        InstanceRecord(url: url, active: true, token: 'jwt'),
      );
      return model;
    }

    final first = await open();
    await first.ensureIcon('pic');
    expect(api.calls, 1);
    expect(first.cachedIcon('pic'), Uint8List.fromList(const [1, 2, 3]));

    final second = await open();
    await second.ensureIcon('pic');
    expect(api.calls, 1);
    expect(second.cachedIcon('pic'), Uint8List.fromList(const [1, 2, 3]));
  });
}

class _MemoryDisk implements IconDisk {
  final files = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String key) async {
    final bytes = files[key];
    if (bytes == null) return null;
    return Uint8List.fromList(bytes);
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    files[key] = Uint8List.fromList(bytes);
  }
}

class _IconApi extends PepeunitApi {
  _IconApi() : super('https://unit.pepeunit.com');

  var calls = 0;

  @override
  Future<InstancePortrait> portrait(String token) async =>
      throw ApiException(404, '');

  @override
  Future<Uint8List> icon(String token, String uuid) async {
    calls++;
    return Uint8List.fromList(const [1, 2, 3]);
  }
}
