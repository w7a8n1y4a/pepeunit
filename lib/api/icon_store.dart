import 'dart:async';
import 'dart:typed_data';

import 'icon_disk.dart';

typedef IconBytes = Map<String, Uint8List>;
typedef IconBatchFetch = Future<IconBytes> Function(List<String> uuids);

/// An icon UUID identifies immutable bytes on one origin. Overlapping pages
/// share the same disk and network read, including single-picture lookups.
class IconStore {
  IconStore({
    IconDisk? disk,
    Future<IconDisk?> Function()? openDisk,
    this.capacity = 256,
  }) : _disk = disk,
       _openDisk = disk == null ? openDisk : null,
       _ready = disk != null || openDisk == null;

  static String keyOf(String origin, String uuid) => '$origin/$uuid';

  static const _batchSize = 50;
  final int capacity;
  final IconBytes memory = {};
  final Future<IconDisk?> Function()? _openDisk;
  final Map<String, Future<IconBytes?>> _inflight = {};
  IconDisk? _disk;
  Future<IconDisk?>? _opening;
  bool _ready;

  Uint8List? peek(String key) {
    final hit = memory.remove(key);
    if (hit != null) memory[key] = hit;
    return hit;
  }

  Uint8List _cache(String key, Uint8List bytes) {
    final copy = Uint8List.fromList(bytes);
    memory.remove(key);
    memory[key] = copy;
    if (memory.length > capacity) memory.remove(memory.keys.first);
    return copy;
  }

  Future<void> remember(String key, Uint8List bytes) async {
    if (bytes.isNotEmpty) await _persist(key, _cache(key, bytes));
  }

  Future<Uint8List> load({
    required String origin,
    required String uuid,
    required Future<Uint8List> Function() fetch,
  }) async {
    final key = keyOf(origin, uuid);
    final hit = peek(key);
    if (hit != null) return hit;
    while (true) {
      final result =
          await (_inflight[key] ??
              _start(origin, [uuid], (_) async => {uuid: await fetch()}));
      if (result != null) return result[uuid] ?? Uint8List(0);
    }
  }

  Future<bool> loadMany({
    required String origin,
    required Iterable<String?> uuids,
    required IconBatchFetch fetch,
    required bool Function() active,
  }) async {
    final ids = uuids
        .whereType<String>()
        .where((uuid) => uuid.isNotEmpty && peek(keyOf(origin, uuid)) == null)
        .toSet()
        .toList();
    var filled = false;
    var start = 0;
    while (start < ids.length && active()) {
      final batch = ids.skip(start).take(_batchSize);
      final missing = <String>[];
      final pending = <Future<IconBytes?>>{};
      for (final uuid in batch) {
        final key = keyOf(origin, uuid);
        if (peek(key) != null) {
          filled = true;
        } else if (_inflight[key] case final task?) {
          pending.add(task);
        } else {
          missing.add(uuid);
        }
      }
      if (missing.isNotEmpty) {
        pending.add(_start(origin, missing, fetch, active: active));
      }
      try {
        final results = await Future.wait(pending);
        // A superseded page may stop after its disk read. Only a live page
        // can take over, using its own current session.
        if (results.contains(null)) continue;
      } catch (_) {
        // A failed icon must not prevent the page or its disk hits rendering.
      }
      if (!active()) break;
      filled |= batch.any((id) => memory.containsKey(keyOf(origin, id)));
      start += _batchSize;
    }
    return filled;
  }

  Future<IconBytes?> _start(
    String origin,
    List<String> ids,
    IconBatchFetch fetch, {
    bool Function()? active,
  }) {
    final keys = {for (final uuid in ids) uuid: keyOf(origin, uuid)};
    final task = _fill(keys, fetch, active).whenComplete(() {
      for (final key in keys.values) {
        _inflight.remove(key);
      }
    });
    for (final key in keys.values) {
      _inflight[key] = task;
    }
    return task;
  }

  Future<IconBytes?> _fill(
    Map<String, String> keys,
    IconBatchFetch fetch,
    bool Function()? active,
  ) async {
    final result = <String, Uint8List>{};
    await Future.wait(
      keys.entries.map((entry) async {
        final stored = await _read(entry.value);
        if (stored != null) result[entry.key] = _cache(entry.value, stored);
      }),
    );
    final missing = keys.keys.where((id) => !result.containsKey(id)).toList();
    if (missing.isEmpty) return result;
    if (active != null && !active()) return null;
    final downloaded = await fetch(missing);
    await Future.wait(
      missing.map((id) async {
        final bytes = downloaded[id];
        if (bytes == null || bytes.isEmpty) return;
        final key = keys[id]!;
        result[id] = _cache(key, bytes);
        await _persist(key, result[id]!);
      }),
    );
    return result;
  }

  Future<IconDisk?> _diskReady() {
    if (_ready) return Future<IconDisk?>.value(_disk);
    return _opening ??= _open();
  }

  Future<IconDisk?> _open() async {
    try {
      final open = _openDisk;
      if (open != null) _disk = await open();
    } catch (_) {
      _disk = null;
    }
    _ready = true;
    return _disk;
  }

  Future<Uint8List?> _read(String key) async {
    try {
      final disk = await _diskReady();
      final stored = await disk?.read(key);
      if (stored == null || stored.isEmpty) return null;
      return stored;
    } catch (_) {
      return null;
    }
  }

  Future<void> _persist(String key, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    try {
      final disk = await _diskReady();
      await disk?.write(key, bytes);
    } catch (_) {}
  }
}
