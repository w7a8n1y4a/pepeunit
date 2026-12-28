import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../locale/error_texts.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../units/manifest.dart';
import '../file_drop.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'library_theme.dart';

/// Validates a unit manifest and generates its README.md.
class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  String? _failure;
  String? _busy;
  String? _dragHot;
  String? _result;
  var _resultOk = false;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final copy = localized(language, 'Скопировать', 'Copy');
    return WorkspacePage(
      title: localized(language, 'Инструменты', 'Tools'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final readme = _tool('readme', language);
              final validate = _tool('validate', language);
              return constraints.maxWidth < 610
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [readme, validate],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 14,
                      children: [
                        Expanded(child: readme),
                        Expanded(child: validate),
                      ],
                    );
            },
          ),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure),
          if (_result case final result?)
            WorkspaceSurface(
              color: _resultOk ? libraryColor : errorColor,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Semantics(liveRegion: true, child: SelectableText(result)),
                  if (!_resultOk)
                    CatalogButton(
                      label: copy,
                      icon: Icons.copy_outlined,
                      hint: 'button-copy',
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: result)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _tool(String id, String language) {
    final readme = id == 'readme';
    final hot = _dragHot == id;
    final title = readme
        ? localized(language, 'Генератор README', 'README generator')
        : localized(language, 'Проверка манифеста', 'Manifest validation');
    return FileDrop(
      enable: _busy == null,
      hot: hot,
      onHot: (entered) => setState(() {
        if (entered || _dragHot == id) _dragHot = entered ? id : null;
      }),
      onDrop: (detail) {
        if (detail.files.isNotEmpty) {
          _process(id, detail.files.first.readAsBytes);
        }
      },
      child: WorkspaceSurface(
        color: hot ? libraryColor : null,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            Text(
              readme
                  ? localized(
                      language,
                      'Создаёт README.md для репозитория аппарата. Требуется вход.',
                      'Creates README.md for the Unit repository. Sign-in is required.',
                    )
                  : localized(
                      language,
                      'Проверяет unit.yml и показывает ошибки с путями к полям.',
                      'Checks unit.yml and shows errors with their field paths.',
                    ),
              style: const TextStyle(color: workspaceSecondary),
            ),
            CatalogButton(
              label: _busy == id
                  ? localized(language, 'Обрабатываем…', 'Working…')
                  : localized(
                      language,
                      'Выбрать $unitManifestFilename',
                      'Choose $unitManifestFilename',
                    ),
              icon: Icons.upload_file,
              hint: id,
              busy: _busy == id,
              onPressed: _busy == null ? () => _pick(id, language) : null,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pick(String id, String language) => _process(
    id,
    () => AppScope.of(context).files.pick(
      dialogTitle: localized(
        language,
        'Выбрать $unitManifestFilename',
        'Choose $unitManifestFilename',
      ),
    ),
  );

  Future<void> _process(String id, Future<Uint8List?> Function() read) async {
    if (_busy != null) return;
    final model = AppScope.of(context);
    if (!model.signedIn &&
        (id == 'readme' ||
            model.federationApiAvailable ||
            model.targetProfilePending)) {
      _fail(model.notSignedIn);
      return;
    }
    final language = model.vault.language;
    setState(() {
      _busy = id;
      _dragHot = null;
      _failure = null;
      _result = null;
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
    if (mounted && saved) {
      final language = model.vault.language;
      setState(() {
        _resultOk = true;
        _result = localized(language, 'README.md сохранён', 'README.md saved');
      });
    }
  }

  Future<void> _validate(
    AppModel model,
    Uint8List bytes,
    String language,
  ) async {
    final issues = await model.validateManifest(bytes);
    if (!mounted) return;
    setState(() {
      _resultOk = issues.isEmpty;
      _result = issues.isEmpty
          ? localized(language, 'Манифест корректен', 'The manifest is valid')
          : issues.map((issue) => _issueText(issue, language)).join('\n\n');
    });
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
      _result = null;
    });
  }
}
