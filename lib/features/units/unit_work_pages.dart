import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'firmware_markdown.dart';

enum _UnitFile { asset, env, topics }

class UnitInstallationContent extends StatefulWidget {
  const UnitInstallationContent({
    required this.unit,
    required this.guide,
    required this.guideBaseUrl,
    required this.guideLoading,
    required this.guideFailure,
    required this.retryGuide,
    super.key,
  });

  final Unit unit;
  final String? guide;
  final Uri? guideBaseUrl;
  final bool guideLoading;
  final String? guideFailure;
  final VoidCallback retryGuide;

  @override
  State<UnitInstallationContent> createState() =>
      _UnitInstallationContentState();
}

class _UnitInstallationContentState extends State<UnitInstallationContent> {
  String? _failure;
  String? _environmentDownloadName;
  _UnitFile? _pending;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final unit = widget.unit;
    final guide = widget.guide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (_failure case final failure?)
          CatalogError(language: language, error: failure),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 14.0;
            final perRow = constraints.maxWidth >= 610
                ? 3
                : constraints.maxWidth >= 400
                ? 2
                : 1;
            final width = (constraints.maxWidth - (perRow - 1) * gap) / perRow;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final file in _UnitFile.values)
                  SizedBox(
                    width: width,
                    child: _fileCard(file, unit, language),
                  ),
              ],
            );
          },
        ),
        DetailSection(
          title: localized(
            language,
            'Инструкция по установке',
            'Installation guide',
          ),
          child: guide != null && guide.trim().isNotEmpty
              ? FirmwareMarkdown(
                  source: guide,
                  baseUrl: widget.guideBaseUrl,
                  accent: addColor,
                )
              : switch ((widget.guideLoading, widget.guideFailure)) {
                  (true, _) => const LinearProgressIndicator(
                    minHeight: 2,
                    color: addColor,
                  ),
                  (false, final failure?) => CatalogError(
                    language: language,
                    error: failure,
                    retry: widget.retryGuide,
                  ),
                  _ => Text(
                    localized(
                      language,
                      'У выбранной версии нет инструкции по установке.',
                      'The selected version has no installation guide.',
                    ),
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                },
        ),
      ],
    );
  }

  Widget _fileCard(_UnitFile file, Unit unit, String language) {
    final available =
        file != _UnitFile.asset ||
        (unit.selectedAssetAvailable &&
            unit.selectedTagUuid != null &&
            unit.asset != null);
    final (title, filename, download) = switch (file) {
      _UnitFile.env => (
        localized(language, 'Окружение', 'Environment'),
        '.env',
        localized(language, 'Скачать окружение', 'Download environment'),
      ),
      _UnitFile.topics => (
        localized(language, 'Топики MQTT', 'MQTT topics'),
        'io_topics.yml',
        localized(language, 'Скачать топики MQTT', 'Download MQTT topics'),
      ),
      _UnitFile.asset => (
        localized(language, 'Файл релиза', 'Release asset'),
        unit.asset ??
            localized(language, 'Файл не выбран', 'No asset selected'),
        localized(language, 'Скачать файл релиза', 'Download release asset'),
      ),
    };
    return WorkspaceSurface(
      key: ValueKey('installation-file-${file.name}'),
      color: file == _UnitFile.asset ? addColor.withValues(alpha: .55) : null,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              SvgPicture.asset(
                'assets/icons/objects/file.svg',
                width: 22,
                height: 22,
              ),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          SelectableText(
            filename,
            style: const TextStyle(color: workspaceSecondary),
          ),
          CatalogButton(
            label: localized(language, 'Скачать', 'Download'),
            semanticLabel: download,
            icon: Icons.download_outlined,
            hint: 'files-${file.name}',
            busy: _pending == file,
            onPressed: available && _pending == null
                ? () => _download(file)
                : null,
          ),
          if (_environmentDownloadName case final downloaded?
              when file == _UnitFile.env)
            Semantics(
              liveRegion: true,
              child: Text(
                localized(
                  language,
                  'Переименуйте скачанный $downloaded в .env перед установкой.',
                  'Rename the downloaded $downloaded to .env before installation.',
                ),
                style: const TextStyle(color: workspaceSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _download(_UnitFile file) async {
    if (_pending != null) return;
    final unit = widget.unit;
    final model = AppScope.of(context);
    setState(() {
      _pending = file;
      _failure = null;
      if (file == _UnitFile.env) _environmentDownloadName = null;
    });
    try {
      if (file == _UnitFile.env) {
        final savedName = await model.saveUnitEnvFile(unit.uuid);
        if (mounted && savedName != null && savedName != '.env') {
          setState(() => _environmentDownloadName = savedName);
        }
        return;
      }
      final tagUuid = unit.selectedTagUuid;
      final asset = unit.asset;
      final (filename, download) = switch (file) {
        _UnitFile.topics => ('io_topics.yml', model.unitIoTopics(unit.uuid)),
        _UnitFile.asset when tagUuid != null && asset != null => (
          asset.split(RegExp(r'[/\\]')).last,
          model.unitFirmware(unit.uuid, tagUuid, asset),
        ),
        _ => throw StateError('Unknown Unit file'),
      };
      final bytes = await download;
      if (mounted) await model.saveBytes(filename, bytes);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }
}

/// Last step before a unit is removed. Back leaves it in place.
class UnitDeletePage extends StatefulWidget {
  const UnitDeletePage({required this.uuid, super.key});

  final String uuid;

  @override
  State<UnitDeletePage> createState() => _UnitDeletePageState();
}

class _UnitDeletePageState extends State<UnitDeletePage> {
  String? _failure;
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    return WorkspacePage(
      title: localized(language, 'Удаление аппарата', 'Delete unit'),
      maxWidth: 760,
      onBack: _busy ? null : () => popOrHome(context),
      child: DetailSection(
        title: localized(language, 'Подтверждение', 'Confirmation'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            Text(
              localized(
                language,
                'Будут удалены аппарат, его входы, выходы, связи и доступы.',
                'This removes the unit, its inputs, outputs, links, and access grants.',
              ),
            ),
            if (_failure case final failure?)
              CatalogError(language: language, error: failure),
            CatalogButton(
              label: localized(language, 'Удалить аппарат', 'Delete unit'),
              icon: Icons.delete_outline,
              hint: 'confirm',
              primary: true,
              danger: true,
              busy: _busy,
              onPressed: _busy ? null : _delete,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await AppScope.of(context).deleteUnit(widget.uuid);
      if (mounted) context.go('/units');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }
}
