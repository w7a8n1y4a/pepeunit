@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:web/web.dart' as web;

@JS('Promise.reject')
external JSPromise<web.FileSystemDirectoryHandle> _reject(JSAny error);

void main() {
  final files = PlatformKeyFilePort();
  final bytes = Uint8List.fromList([0x41, 0x3d, 0x31, 0x0a]);
  const pickerKey = 'showDirectoryPicker';
  const folderName = 'configuration-download';

  setUp(() {
    final originalPicker = globalContext[pickerKey];
    addTearDown(() => globalContext[pickerKey] = originalPicker);
  });

  Future<web.FileSystemDirectoryHandle> testDirectory() async {
    final root = await web.window.navigator.storage.getDirectory().toDart;
    final directory = await root
        .getDirectoryHandle(
          folderName,
          web.FileSystemGetDirectoryOptions(create: true),
        )
        .toDart;
    addTearDown(
      () => root
          .removeEntry(folderName, web.FileSystemRemoveOptions(recursive: true))
          .toDart,
    );
    return directory;
  }

  Future<({String name, Uint8List bytes})> trackDownload(
    Future<void> Function() save,
  ) async {
    String? name;
    String? url;
    final onClick = ((web.Event event) {
      final link = event.target as web.HTMLAnchorElement;
      event.preventDefault();
      name = link.download;
      url = link.href;
    }).toJS;
    web.document.addEventListener('click', onClick);
    try {
      await save();
      final response = await web.window.fetch(url!.toJS).toDart;
      final buffer = await response.arrayBuffer().toDart;
      return (name: name!, bytes: buffer.toDart.asUint8List());
    } finally {
      web.document.removeEventListener('click', onClick);
    }
  }

  test(
    'browser saves the .env name and contents in the chosen folder',
    () async {
      final directory = await testDirectory();
      var pickerOpened = false;
      globalContext[pickerKey] = ((JSObject options) {
        expect((options['mode'] as JSString).toDart, 'readwrite');
        pickerOpened = true;
        return Future.value(directory).toJS;
      }).toJS;

      final name = await files.saveEnvironment(
        loadBytes: () async {
          expect(pickerOpened, isTrue);
          return bytes;
        },
      );
      expect(name, '.env');
      final handle = await directory.getFileHandle('.env').toDart;
      final file = await handle.getFile().toDart;
      final contents = await file.arrayBuffer().toDart;
      expect(file.name, '.env');
      expect(contents.toDart.asUint8List(), bytes);
    },
  );

  test('canceling the folder picker does not fetch the environment', () async {
    globalContext[pickerKey] = ((JSObject options) {
      return _reject(web.DOMException('Dismissed', 'AbortError'));
    }).toJS;

    final name = await files.saveEnvironment(
      loadBytes: () async => throw StateError('Unexpected download'),
    );
    expect(name, isNull);
  });

  test('downloads a fallback name without a folder picker', () async {
    globalContext[pickerKey] = null;
    final download = await trackDownload(() async {
      expect(
        await files.saveEnvironment(loadBytes: () async => bytes),
        'pepeunit.env',
      );
    });
    expect(download.name, 'pepeunit.env');
    expect(download.bytes, bytes);
  });

  test(
    'downloads ordinary files even when the name has no extension',
    () async {
      for (final name in ['firmware', 'topics.json']) {
        final download = await trackDownload(() async {
          expect(await files.save(fileName: name, bytes: bytes), isTrue);
        });
        expect(download.name, name);
        expect(download.bytes, bytes);
      }
    },
  );

  test('fallback keeps any existing .env file intact', () async {
    final directory = await testDirectory();
    final existing = await directory
        .getFileHandle('.env', web.FileSystemGetFileOptions(create: true))
        .toDart;
    final original = Uint8List.fromList([1, 2, 3]);
    final writer = await existing.createWritable().toDart;
    await writer.write(original.toJS).toDart;
    await writer.close().toDart;
    globalContext[pickerKey] = ((JSObject options) => Future.value(
      directory,
    ).toJS).toJS;

    final download = await trackDownload(() async {
      expect(
        await files.saveEnvironment(loadBytes: () async => bytes),
        'pepeunit.env',
      );
    });
    expect(download.name, 'pepeunit.env');
    expect(download.bytes, bytes);
    final file = await existing.getFile().toDart;
    final contents = await file.arrayBuffer().toDart;
    expect(contents.toDart.asUint8List(), original);
  });
}
