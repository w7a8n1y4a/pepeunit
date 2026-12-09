import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/icon_file.dart';
import '../../app_scope.dart';
import '../../hive/hex_order.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'unit_facts.dart';
import 'unit_forms.dart';
import 'unit_io_pages.dart';
import 'unit_panels.dart';

enum UnitView { overview, settings, operations }

class UnitPage extends StatefulWidget {
  const UnitPage({
    required this.uuid,
    this.initialView = UnitView.overview,
    super.key,
  });

  final String uuid;
  final UnitView initialView;

  @override
  State<UnitPage> createState() => _UnitPageState();
}

class _UnitPageState extends State<UnitPage> {
  Unit? _unit;
  RegistryRepo? _repo;
  int? _access;
  String? _failure;
  var _loading = true;
  late var _view = widget.initialView;
  String? _reader;
  var _current = false;
  var _seen = false;
  Timer? _poll;
  var _polls = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = ModalRoute.of(context)?.isCurrent ?? true;
    if (now && !_current && _seen) _load();
    _current = now;
  }

  @override
  void didUpdateWidget(UnitPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uuid == widget.uuid) return;
    _stop();
    _unit = null;
    _repo = null;
    _view = widget.initialView;
    _reader = null;
    _access = null;
    _load();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final unit = _unit;
    final owned =
        unit != null && unitOwnedBy(unit.creatorUuid, model.target?.userUuid);
    final path = '/units/${widget.uuid}';
    if (_reader case final reader?) {
      void close() => setState(() => _reader = null);
      return switch (reader) {
        'logs' => UnitLogPanel(uuid: widget.uuid, onClose: close),
        'storage' => UnitStoragePanel(uuid: widget.uuid, onClose: close),
        _ => UnitEnvPanel(uuid: widget.uuid, onClose: close),
      };
    }
    return WorkspacePage(
      title: unit == null || unit.name.isEmpty
          ? localized(language, 'Аппарат', 'Unit')
          : unit.name,
      onBack: () => popOrHome(context),
      actions: [
        CatalogButton(
          label: localized(language, 'Обновить', 'Refresh'),
          icon: Icons.refresh,
          hint: 'card',
          onPressed: _loading ? null : _load,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure, retry: _load),
          if (unit != null)
            DetailLayout(
              side: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  DetailPortrait(
                    portrait: UnitAvatar(
                      key: ValueKey(unit.uuid),
                      unit: unit,
                      editable: owned,
                      enabled: !_loading,
                      onSaved: (updated) => setState(() => _unit = updated),
                    ),
                    child: _portraitDetails(unit, language, owned),
                  ),
                  if (unit.repoUuid.isNotEmpty)
                    WorkspaceSurface(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DetailLink(
                            label: switch (_repo) {
                              final repo? => _repositoryName(
                                repo.repositoryUrl,
                              ),
                              null => localized(
                                language,
                                'Репозиторий',
                                'Repository',
                              ),
                            },
                            icon: Icons.code,
                            hint: 'repo',
                            labelMaxLines: 1,
                            onPressed: () =>
                                context.push('/registry/repo/${unit.repoUuid}'),
                          ),
                          if (_repo case final repo?)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(36, 0, 10, 4),
                              child: DefaultTextStyle.merge(
                                style: const TextStyle(
                                  color: workspaceSecondary,
                                ),
                                child: Wrap(
                                  spacing: 6,
                                  children: [
                                    Text(
                                      repoAccessLabel(language, repo.public),
                                    ),
                                    const Text('·'),
                                    Text(
                                      pieceCount(language, repo.childUnitCount),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  WorkspaceSurface(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _tab(
                          UnitView.overview,
                          localized(language, 'Обзор', 'Overview'),
                          Icons.dashboard_outlined,
                          'overview',
                        ),
                        if (owned)
                          _tab(
                            UnitView.settings,
                            localized(language, 'Настройки', 'Settings'),
                            Icons.settings_outlined,
                            'settings',
                          ),
                        if (owned && unit.visibility == 'Private')
                          DetailLink(
                            label: localized(language, 'Доступы', 'Access'),
                            icon: Icons.people_outline,
                            hint: 'access',
                            trailing: _access?.toString(),
                            onPressed: () => context.push('$path/access'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              content: switch (_view) {
                UnitView.settings when owned => UnitSettingsPage(
                  key: ValueKey(unit.uuid),
                  uuid: widget.uuid,
                  embedded: true,
                  initialUnit: unit,
                  branches: _repo?.branches ?? const [],
                  onSaved: (updated) {
                    setState(() => _unit = updated);
                    if (updated.visibility != unit.visibility) {
                      unawaited(_loadAccess(updated));
                    }
                  },
                ),
                _ => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    if (_view != UnitView.operations || !owned)
                      _overview(unit, language),
                    if (owned) _operations(path, language),
                    if (_view != UnitView.operations || !owned)
                      DetailSection(
                        title: localized(
                          language,
                          'Входы и выходы',
                          'Inputs and outputs',
                        ),
                        child: UnitIoListPage(
                          uuid: widget.uuid,
                          scope: scaleTickMax,
                          embedded: true,
                        ),
                      ),
                  ],
                ),
              },
            ),
        ],
      ),
    );
  }

  Widget _portraitDetails(Unit unit, String language, bool owned) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 5,
    children: [
      if (owned)
        const Text(
          'PNG · $iconSide × $iconSide',
          style: TextStyle(color: workspaceSecondary),
        ),
      Text(unitVisibilityLabel(language, unit.visibility)),
      if (unit.currentTag ?? unit.branch case final tag when tag.isNotEmpty)
        Text(tag, style: const TextStyle(color: workspaceSecondary)),
    ],
  );

  String _repositoryName(String url) {
    final path = Uri.tryParse(url)?.pathSegments;
    final name = path?.where((part) => part.isNotEmpty).lastOrNull;
    return repoCaption(name ?? url, maxLength: null);
  }

  Widget _tab(UnitView view, String title, IconData icon, String hint) =>
      DetailLink(
        label: title,
        icon: icon,
        hint: hint,
        selected: _view == view,
        onPressed: () => setState(() => _view = view),
      );

  Widget _overview(Unit unit, String language) => DetailSection(
    title: localized(language, 'Состояние аппарата', 'Unit status'),
    child: UnitFacts(unit: unit, language: language),
  );

  Widget _operations(String path, String language) => DetailSection(
    title: localized(language, 'Управление аппаратом', 'Manage unit'),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        CatalogButton(
          label: localized(
            language,
            'Переменные окружения',
            'Environment variables',
          ),
          icon: Icons.tune,
          hint: 'env',
          primary: true,
          onPressed: () => setState(() => _reader = 'env'),
        ),
        CatalogButton(
          label: localized(language, 'Логи', 'Logs'),
          icon: Icons.terminal,
          hint: 'logs',
          onPressed: () => setState(() => _reader = 'logs'),
        ),
        CatalogButton(
          label: localized(language, 'Хранилище', 'Storage'),
          icon: Icons.storage,
          hint: 'state',
          onPressed: () => setState(() => _reader = 'storage'),
        ),
        CatalogButton(
          label: localized(language, 'Файлы аппарата', 'Unit files'),
          icon: Icons.folder_open,
          hint: 'files',
          onPressed: () => context.push('$path/work/files'),
        ),
        CatalogButton(
          label: localized(language, 'Удалить аппарат', 'Delete unit'),
          icon: Icons.delete_outline,
          hint: 'delete',
          primary: true,
          danger: true,
          onPressed: () => context.push('$path/work/delete'),
        ),
      ],
    ),
  );

  /// Users and units together. Only the creator of a private unit sees the cell.
  Future<void> _loadAccess(Unit unit) async {
    final model = AppScope.of(context);
    if (unit.visibility != 'Private' ||
        !unitOwnedBy(unit.creatorUuid, model.target?.userUuid)) {
      if (_access != null) setState(() => _access = null);
      return;
    }
    try {
      final page = await model.accessGrants(
        resourceUuid: widget.uuid,
        resourceType: 'Unit',
        offset: 0,
        limit: 1,
      );
      if (mounted) setState(() => _access = page.count);
    } catch (_) {
      // The cell stays without a count; the access screen shows the error.
    }
  }

  Future<void> _loadRepo(Unit unit) async {
    if (unit.repoUuid.isEmpty) return;
    try {
      final repo = await AppScope.of(context).readRepo(unit.repoUuid);
      if (!mounted ||
          widget.uuid != unit.uuid ||
          _unit?.repoUuid != unit.repoUuid) {
        return;
      }
      setState(() => _repo = repo);
    } catch (_) {
      // Missing repository access must not hide the unit's information.
    }
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _seen = true;
        _failure = model.notSignedIn;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final uuid = widget.uuid;
      final unit = await model.readUnit(uuid);
      if (!mounted || widget.uuid != uuid) return;
      setState(() {
        _unit = unit;
        if (_repo?.uuid != unit.repoUuid) _repo = null;
        _loading = false;
        _seen = true;
      });
      _watch(unit);
      unawaited(_loadRepo(unit));
      unawaited(_loadAccess(unit));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _seen = true;
        _failure = '$error';
      });
    }
  }

  void _watch(Unit unit) {
    if (unit.firmwareStatus != 'RequestSent') {
      _stop();
      return;
    }
    if (_poll != null) return;
    _polls = 0;
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _again());
  }

  Future<void> _again() async {
    _polls++;
    if (_polls > 6) {
      _stop();
      if (mounted) setState(() {});
      return;
    }
    try {
      final unit = await AppScope.of(context).readUnit(widget.uuid);
      if (!mounted) return;
      setState(() => _unit = unit);
      if (unit.firmwareStatus != 'RequestSent') _stop();
    } catch (_) {}
  }

  void _stop() {
    _poll?.cancel();
    _poll = null;
  }
}

/// Entry point kept for bookmarked operations pages.
class UnitWorkPage extends StatelessWidget {
  const UnitWorkPage({required this.uuid, super.key});

  final String uuid;

  @override
  Widget build(BuildContext context) =>
      UnitPage(uuid: uuid, initialView: UnitView.operations);
}
