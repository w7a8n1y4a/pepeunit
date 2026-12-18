import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../locale/failure.dart';
import 'file_save.dart' if (dart.library.js_interop) 'file_save_web.dart';

const _fileTooLarge = LocalFailure(
  'Выбранный файл слишком большой.',
  'The selected file is too large.',
);

abstract class KeyFilePort {
  Future<Uint8List?> pick({
    String? dialogTitle,
    List<String>? extensions,
    int? maxBytes,
  });

  /// False when the person dismissed the dialog.
  Future<bool> save({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
  });

  /// Returns the suggested file name, or null when native saving was canceled.
  ///
  /// Browser downloads use `pepeunit.env`.
  Future<String?> saveEnvironment({
    required Future<Uint8List> Function() loadBytes,
    String? dialogTitle,
  });
}

class MemoryKeyFilePort implements KeyFilePort {
  Uint8List? nextPick;
  bool failSave = false;
  bool cancelSave = false;
  Uint8List? saved;
  String? savedName;

  @override
  Future<Uint8List?> pick({
    String? dialogTitle,
    List<String>? extensions,
    int? maxBytes,
  }) async {
    final bytes = nextPick;
    if (bytes == null) return null;
    if (maxBytes != null && bytes.length > maxBytes) throw _fileTooLarge;
    return Uint8List.fromList(bytes);
  }

  @override
  Future<bool> save({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
  }) async {
    if (failSave) throw StateError('save failed');
    if (cancelSave) return false;
    savedName = fileName;
    saved = Uint8List.fromList(bytes);
    return true;
  }

  @override
  Future<String?> saveEnvironment({
    required Future<Uint8List> Function() loadBytes,
    String? dialogTitle,
  }) async {
    const name = '.env';
    final saved = await save(
      fileName: name,
      bytes: await loadBytes(),
      dialogTitle: dialogTitle,
    );
    return saved ? name : null;
  }
}

class PlatformKeyFilePort implements KeyFilePort {
  @override
  Future<Uint8List?> pick({
    String? dialogTitle,
    List<String>? extensions,
    int? maxBytes,
  }) async {
    final file = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      type: extensions == null ? FileType.any : FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return null;
    if (maxBytes != null && (await file.length() ?? 0) > maxBytes) {
      throw _fileTooLarge;
    }
    final bytes = await file.readAsBytes();
    if (maxBytes != null && bytes.length > maxBytes) throw _fileTooLarge;
    return bytes;
  }

  @override
  Future<bool> save({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
  }) => saveDownloadedFile(
    fileName: fileName,
    bytes: bytes,
    dialogTitle: dialogTitle,
  );

  @override
  Future<String?> saveEnvironment({
    required Future<Uint8List> Function() loadBytes,
    String? dialogTitle,
  }) => saveEnvironmentFile(loadBytes: loadBytes, dialogTitle: dialogTitle);
}
