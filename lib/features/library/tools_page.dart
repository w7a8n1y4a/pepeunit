import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_motion.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../locale/error_texts.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/manifest.dart';
import '../code/code_modal.dart';
import '../file_drop.dart';
import '../hex_page.dart';
import 'library_menu_page.dart';

/// Validates a unit manifest and generates its README.md.
class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  String? _failure;
  var _failureOpen = false;
  String? _busy;
  String? _dragHot;
  HexEcho? _echo;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = cardBoard(const ['readme', 'validate'], wide: wide);
    final slots = [for (final slot in board) _slot(slot, language)];
    appendError(
      slots,
      message: _failure,
      open: _failureOpen,
      language: language,
      wide: wide,
    );
    return HexPage(
      slots: slots,
      echo: _echo,
      onTap: (id) => _tap(id, language),
      wrap: (slot, child) {
        if (slot.id != 'readme' && slot.id != 'validate') return child;
        return FileDrop(
          enable: _busy == null,
          hot: _dragHot == slot.id,
          onHot: (hot) => setState(() {
            if (hot || _dragHot == slot.id) _dragHot = hot ? slot.id : null;
          }),
          onDrop: (detail) {
            if (detail.files.isNotEmpty) {
              _process(slot.id, detail.files.first.readAsBytes);
            }
          },
          child: child,
        );
      },
    );
  }

  HexSlot _slot(BoardSlot slot, String language) {
    if (slot.id == 'back') return backSlot(language, q: slot.q, r: slot.r);
    final readme = slot.id == 'readme';
    return HexSlot(
      id: slot.id,
      title: readme
          ? localized(language, 'Генератор README', 'README generator')
          : localized(language, 'Проверить манифест', 'Validate manifest'),
      color: dropColor(_dragHot == slot.id, libraryColor),
      busy: _busy == slot.id,
      enabled: _busy == null,
      q: slot.q,
      r: slot.r,
      icon: 'assets/icons/objects/file.svg',
      center: readme ? '.md' : '.yml',
    );
  }

  Future<void> _tap(String id, String language) async {
    switch (id) {
      case 'back':
        popOrHome(context);
      case 'error':
        setState(() => _failureOpen = true);
      case 'readme' || 'validate':
        final model = AppScope.of(context);
        await _process(
          id,
          () => model.files.pick(
            dialogTitle: localized(
              language,
              'Выбрать $unitManifestFilename',
              'Choose $unitManifestFilename',
            ),
          ),
        );
    }
  }

  Future<void> _process(String id, Future<Uint8List?> Function() read) async {
    if (_busy != null) return;
    final model = AppScope.of(context);
    if (id == 'readme' && !model.signedIn) {
      _fail(model.notSignedIn);
      return;
    }
    final language = model.vault.language;
    setState(() {
      _busy = id;
      _dragHot = null;
      _failure = null;
      _failureOpen = false;
    });
    try {
      final Uint8List? bytes;
      try {
        bytes = await read();
      } catch (_) {
        throw const LocalFailure(
          'Не удалось прочитать файл',
          'The file could not be read',
        );
      }
      if (!mounted || bytes == null) return;
      if (bytes.isEmpty) {
        throw const LocalFailure('Файл пустой', 'The file is empty');
      }
      if (id == 'readme') {
        await _generate(model, bytes);
      } else {
        await _validate(model, bytes, language);
      }
    } catch (error) {
      if (mounted) _fail('$error');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _generate(AppModel model, Uint8List bytes) async {
    final text = await model.manifestReadme(bytes);
    if (!mounted) return;
    final saved = await model.saveBytes(
      'README.md',
      Uint8List.fromList(utf8.encode(text)),
    );
    if (mounted && saved) setState(() => _echo = HexEcho(ok: true));
  }

  Future<void> _validate(
    AppModel model,
    Uint8List bytes,
    String language,
  ) async {
    final issues = await model.validateManifest(bytes);
    if (!mounted) return;
    setState(() {
      _busy = null;
      _echo = HexEcho(ok: issues.isEmpty);
    });
    await showCodeText(
      context,
      title: localized(language, 'Проверка манифеста', 'Manifest validation'),
      color: issues.isEmpty ? libraryColor : errorColor,
      text: issues.isEmpty
          ? localized(language, 'Манифест корректен', 'The manifest is valid')
          : issues.map((issue) => _issueText(issue, language)).join('\n\n'),
    );
  }

  String _issueText(ManifestIssue issue, String language) {
    final path = issue.path.isEmpty ? r'$' : issue.path.join('.');
    final name = ErrorCatalog.nameOf(issue.code);
    final message = errorTexts[language]?[name];
    return ['$path [${issue.code}]', ?message, issue.message].join('\n');
  }

  void _fail(String message) {
    setState(() {
      _dragHot = null;
      _failure = message;
      _failureOpen = false;
      _echo = HexEcho(ok: false);
    });
  }
}
