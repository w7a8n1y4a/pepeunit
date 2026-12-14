import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

@JS('showDirectoryPicker')
external JSFunction? get _directoryPicker;

@JS('showDirectoryPicker')
external JSPromise<web.FileSystemDirectoryHandle> _chooseDirectory(
  _DirectoryPickerOptions options,
);

extension type _DirectoryPickerOptions._(JSObject _) implements JSObject {
  external factory _DirectoryPickerOptions({required String mode});
}

Future<String?> saveEnvironmentFile({
  required Future<Uint8List> Function() loadBytes,
  String? dialogTitle,
}) async {
  const name = '.env';
  if (_directoryPicker != null) {
    final web.FileSystemDirectoryHandle directory;
    try {
      // The picker needs the click's activation, so open it before loading data.
      directory = await _chooseDirectory(
        _DirectoryPickerOptions(mode: 'readwrite'),
      ).toDart;
    } catch (error) {
      if (_isDomError(error, 'AbortError')) return null;
      if (_isDomError(error, 'SecurityError') ||
          _isDomError(error, 'NotAllowedError')) {
        return _downloadFallback(await loadBytes());
      }
      rethrow;
    }

    // Chrome strips the leading period from ordinary downloads. A directory
    // handle can create the exact name without silently replacing an old file.
    if (await _isAvailable(directory, name)) {
      final bytes = await loadBytes();
      if (await _isAvailable(directory, name)) {
        final file = await directory
            .getFileHandle(name, web.FileSystemGetFileOptions(create: true))
            .toDart;
        final stream = await file.createWritable().toDart;
        await stream.write(bytes.toJS).toDart;
        await stream.close().toDart;
        return name;
      }
      return _downloadFallback(bytes);
    }
  }
  return _downloadFallback(await loadBytes());
}

Future<bool> _isAvailable(
  web.FileSystemDirectoryHandle directory,
  String name,
) async {
  try {
    await directory.getFileHandle(name).toDart;
    return false;
  } catch (error) {
    if (_isDomError(error, 'NotFoundError')) return true;
    if (_isDomError(error, 'TypeMismatchError')) return false;
    rethrow;
  }
}

bool _isDomError(Object error, String name) {
  final value = error as JSAny;
  return value.isA<web.DOMException>() &&
      (value as web.DOMException).name == name;
}

String _downloadFallback(Uint8List bytes) {
  const fileName = 'pepeunit.env';
  _download(fileName, bytes);
  return fileName;
}

Future<bool> saveDownloadedFile({
  required String fileName,
  required Uint8List bytes,
  String? dialogTitle,
}) async {
  _download(fileName, bytes);
  return true;
}

void _download(String fileName, Uint8List bytes) {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/octet-stream'),
  );
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(link);
  try {
    link.click();
  } finally {
    link.remove();
    Timer(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
  }
}
