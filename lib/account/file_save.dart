import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<bool> saveDownloadedFile({
  required String fileName,
  required Uint8List bytes,
  String? dialogTitle,
}) async {
  final uri = await FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    dialogTitle: dialogTitle,
  );
  return uri != null;
}

Future<String?> saveEnvironmentFile({
  required Future<Uint8List> Function() loadBytes,
  String? dialogTitle,
}) async {
  const name = '.env';
  final saved = await saveDownloadedFile(
    fileName: name,
    bytes: await loadBytes(),
    dialogTitle: dialogTitle,
  );
  return saved ? name : null;
}
