import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'file_save.dart' if (dart.library.js_interop) 'file_save_web.dart';

abstract class KeyFilePort {
  Future<Uint8List?> pick({String? dialogTitle});

  /// False when the person dismissed the dialog.
  Future<bool> save({
    required String fileName,
    required Uint8List bytes,
    String? dialogTitle,
  });

  /// Returns the saved name, or null when the person canceled.
  ///
  /// The browser may download `pepeunit.env` when it cannot save `.env`.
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
  Future<Uint8List?> pick({String? dialogTitle}) async =>
      nextPick == null ? null : Uint8List.fromList(nextPick!);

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
  Future<Uint8List?> pick({String? dialogTitle}) async {
    final file = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      type: FileType.any,
    );
    if (file == null) return null;
    return file.readAsBytes();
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
