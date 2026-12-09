import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';

enum _UnitFile { env, topics, asset }

class UnitFilesPage extends StatefulWidget {
  const UnitFilesPage({required this.uuid, super.key});

  final String uuid;

  @override
  State<UnitFilesPage> createState() => _UnitFilesPageState();
}

class _UnitFilesPageState extends State<UnitFilesPage> {
  Unit? _unit;
  String? _failure;
  var _loading = true;
  _UnitFile? _pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final unit = _unit;
    final files = [
      _UnitFile.env,
      _UnitFile.topics,
      if (unit?.selectedAssetAvailable == true &&
          unit?.selectedTagUuid != null &&
          unit?.asset != null)
        _UnitFile.asset,
    ];
    return WorkspacePage(
      title: localized(language, 'Файлы аппарата', 'Unit files'),
      onBack: () => popOrHome(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_failure case final failure?)
            CatalogError(
              language: language,
              error: failure,
              retry: unit == null ? _load : null,
            ),
          if (unit != null)
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 14.0;
                final perRow = constraints.maxWidth >= 740
                    ? files.length
                    : constraints.maxWidth >= 480
                    ? 2
                    : 1;
                final width =
                    (constraints.maxWidth - (perRow - 1) * gap) / perRow;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final file in files)
                      SizedBox(
                        width: width,
                        child: _fileCard(file, unit, language),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _fileCard(_UnitFile file, Unit unit, String language) {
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
        unit.asset!,
        localized(language, 'Скачать файл релиза', 'Download release asset'),
      ),
    };
    return WorkspaceSurface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          SvgPicture.asset(
            'assets/icons/objects/file.svg',
            width: 40,
            height: 40,
          ),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          SelectableText(
            filename,
            style: const TextStyle(color: workspaceSecondary),
          ),
          CatalogButton(
            label: localized(language, 'Скачать', 'Download'),
            semanticLabel: download,
            icon: Icons.download_outlined,
            hint: file.name,
            busy: _pending == file,
            onPressed: _pending == null ? () => _download(file) : null,
          ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final unit = await AppScope.of(context).readUnit(widget.uuid);
      if (mounted) setState(() => _unit = unit);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(_UnitFile file) async {
    final unit = _unit;
    if (unit == null || _pending != null) return;
    final model = AppScope.of(context);
    setState(() {
      _pending = file;
      _failure = null;
    });
    try {
      final tagUuid = unit.selectedTagUuid;
      final asset = unit.asset;
      final (filename, download) = switch (file) {
        _UnitFile.env => ('.env', model.unitEnvFile(widget.uuid)),
        _UnitFile.topics => ('io_topics.yml', model.unitIoTopics(widget.uuid)),
        _UnitFile.asset when tagUuid != null && asset != null => (
          asset.split(RegExp(r'[/\\]')).last,
          model.unitFirmware(widget.uuid, tagUuid, asset),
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
