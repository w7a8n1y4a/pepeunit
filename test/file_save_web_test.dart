@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:web/web.dart' as web;

void main() {
  final files = PlatformKeyFilePort();
  final bytes = Uint8List.fromList([0x41, 0x3d, 0x31, 0x0a]);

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
    'downloads the environment even when a folder picker is available',
    () async {
      const pickerKey = 'showDirectoryPicker';
      final originalPicker = globalContext[pickerKey];
      addTearDown(() => globalContext[pickerKey] = originalPicker);
      var pickerOpened = false;
      globalContext[pickerKey] = ((JSObject _) {
        pickerOpened = true;
      }).toJS;

      final download = await trackDownload(() async {
        expect(
          await files.saveEnvironment(loadBytes: () async => bytes),
          'pepeunit.env',
        );
      });
      expect(pickerOpened, isFalse);
      expect(download.name, 'pepeunit.env');
      expect(download.bytes, bytes);
    },
  );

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
}
