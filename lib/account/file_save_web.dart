import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<String> saveEnvironmentFile({
  required Future<Uint8List> Function() loadBytes,
  String? dialogTitle,
}) async {
  // Chromium strips a leading dot from the suggested download name.
  const fileName = 'pepeunit.env';
  _download(fileName, await loadBytes());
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
