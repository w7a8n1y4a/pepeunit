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
import 'unit_override_panel.dart';

enum _UnitFile { asset, env, topics }

class UnitCommandsContent extends StatelessWidget {
  const UnitCommandsContent({
    required this.language,
    required this.assetAvailable,
    required this.enabled,
    required this.pending,
    required this.sent,
    required this.failure,
    required this.onSend,
    super.key,
  });

  final String language;
  final bool assetAvailable;
  final bool enabled;
  final String? pending;
  final String? sent;
  final String? failure;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    final commands = [
      (
        'update',
        localized(
          language,
          'Обновить до выбранного тега',
          'Update to selected tag',
        ),
        Icons.system_update_alt,
      ),
      for (final entry in unitInputCommands.entries)
        (
          entry.key,
          unitCommandLabel(language, entry.value),
          switch (entry.value) {
            'Reset' => Icons.restart_alt,
            'LogSync' => Icons.terminal,
            'EnvUpdate' => Icons.tune,
            _ => Icons.swap_horiz,
          },
        ),
    ];
    return DetailSection(
      title: localized(language, 'Команды аппарата', 'Unit commands'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (failure case final error?)
            CatalogError(language: language, error: error),
          for (final (topic, label, icon) in commands) ...[
            CatalogButton(
              label: label,
              icon: icon,
              hint: 'command-${topic.replaceAll('_', '-')}',
              fullWidth: true,
              busy: pending == topic,
              onPressed:
                  enabled &&
                      pending == null &&
                      (topic != 'update' || assetAvailable)
                  ? () => onSend(topic)
                  : null,
            ),
            if (topic == 'update' && !assetAvailable)
              Text(
                localized(
                  language,
                  'У выбранного тега нет файла релиза.',
                  'The selected tag has no release asset.',
                ),
                style: const TextStyle(color: workspaceSecondary),
              ),
            if (sent == topic)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: WorkspaceStatus(
                  label: localized(
                    language,
                    'Команда отправлена',
                    'Command sent',
                  ),
                  tone: WorkspaceStatusTone.success,
                  live: true,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class UnitInstallationContent extends StatefulWidget {
  const UnitInstallationContent({
    required this.unit,
    required this.guide,
    required this.guideBaseUrl,
    this.diagram,
    required this.guideLoading,
    required this.guideFailure,
    required this.retryGuide,
    required this.reloadUnit,
    super.key,
  });

  final Unit unit;
  final String? guide;
  final Uri? guideBaseUrl;
  final Uri? diagram;
  final bool guideLoading;
  final String? guideFailure;
  final VoidCallback retryGuide;
  final Future<void> Function() reloadUnit;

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
        if (AppScope.of(context).federationApiAvailable &&
            AppScope.of(context).signedIn &&
            unitOwnedBy(
              unit.creatorUuid,
              AppScope.of(context).target?.userUuid,
            ))
          UnitOverridePanel(unit: unit, onChanged: widget.reloadUnit),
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
        if (widget.diagram case final diagram?)
          FirmwareDiagram(image: diagram, language: language),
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
