import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/icon_file.dart';
import '../../app_scope.dart';
import '../../hive/hex_order.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'unit_facts.dart';
import 'unit_forms.dart';
import 'unit_io_pages.dart';
import 'unit_panels.dart';
import 'unit_work_pages.dart';

enum UnitView {
  overview('Обзор', 'Overview', Icons.dashboard_outlined, 'overview'),
  io('Входы и выходы', 'Inputs and outputs', Icons.swap_horiz, 'nodes'),
  environment(
    'Переменные окружения',
    'Environment variables',
    Icons.tune,
    'env',
    ownerOnly: true,
  ),
  logs('Логи', 'Logs', Icons.terminal, 'logs', ownerOnly: true),
  storage('Хранилище', 'Storage', Icons.storage, 'state', ownerOnly: true),
  files(
    'Файлы аппарата',
    'Unit files',
    Icons.folder_open,
    'files',
    ownerOnly: true,
  ),
  settings(
    'Настройки',
    'Settings',
    Icons.settings_outlined,
    'settings',
    ownerOnly: true,
  );

  const UnitView(
    this.ru,
    this.en,
    this.icon,
    this.hint, {
    this.ownerOnly = false,
  });

  final String ru;
  final String en;
  final IconData icon;
  final String hint;
  final bool ownerOnly;

  String label(String language) => localized(language, ru, en);

  static UnitView fromQuery(String? view) =>
      values.where((section) => section.name == view).firstOrNull ?? overview;
}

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
  static const _scrollGutter = 8.0;
  final _scroll = ScrollController();
  Unit? _unit;
  RegistryRepo? _repo;
  int? _access;
  String? _failure;
  var _loading = true;
  late var _view = widget.initialView;
  var _current = false;
  var _seen = false;
  Timer? _poll;
  var _polls = 0;
  Object? _firmwareRequest;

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
    if (oldWidget.initialView != widget.initialView) {
      _view = widget.initialView;
      _resetScroll();
    }
    if (oldWidget.uuid == widget.uuid) return;
    _stop();
    _unit = null;
    _repo = null;
    _firmwareRequest = null;
    _view = widget.initialView;
    _access = null;
    _resetScroll();
    _load();
  }

  @override
  void dispose() {
    _stop();
    _scroll.dispose();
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
    final active = _view.ownerOnly && !owned ? UnitView.overview : _view;
    final options = UnitView.values
        .where((view) => owned || !view.ownerOnly)
        .toList();
    final portrait = unit == null
        ? null
        : DetailPortrait(
            portrait: UnitAvatar(
              key: ValueKey(unit.uuid),
              unit: unit,
              editable: owned,
              enabled: !_loading,
              onSaved: (updated) => setState(() => _unit = updated),
            ),
            child: _portraitDetails(unit, language, owned),
          );
    final repository = unit == null || unit.repoUuid.isEmpty
        ? null
        : _repository(unit, language);
    final access = owned && unit.visibility == 'Private'
        ? DetailLink(
            label: localized(language, 'Доступы', 'Access'),
            icon: Icons.people_outline,
            hint: 'access',
            trailing: _access?.toString(),
            onPressed: () => context.push('$path/access'),
          )
        : null;
    final delete = owned
        ? CatalogButton(
            label: localized(language, 'Удалить аппарат', 'Delete unit'),
            icon: Icons.delete_outline,
            hint: 'delete',
            primary: true,
            danger: true,
            fullWidth: true,
            onPressed: () => context.push('$path/work/delete'),
          )
        : null;
    Widget sectionBody(double height) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_failure case final failure?)
          CatalogError(language: language, error: failure, retry: _load),
        if (unit != null)
          _content(active, unit, language, height, owned: owned),
      ],
    );
    CatalogButton refresh({bool iconOnly = false}) => CatalogButton(
      label: localized(language, 'Обновить', 'Refresh'),
      icon: Icons.refresh,
      iconOnly: iconOnly,
      hint: 'card',
      onPressed: _loading ? null : _load,
    );
    return LayoutBuilder(
      builder: (context, viewport) => WorkspacePage(
        title: unit == null || unit.name.isEmpty
            ? localized(language, 'Аппарат', 'Unit')
            : unit.name,
        onBack: viewport.maxHeight < 300 ? null : () => popOrHome(context),
        actions: [refresh()],
        compactActions: [refresh(iconOnly: true)],
        scrollable: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxWidth < detailSideMinWidth + _scrollGutter;
            final body = sectionBody(
              constraints.maxHeight - (compact ? 56 : 0),
            );
            if (unit == null || constraints.maxHeight < 70) return _body(body);
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  HintTarget(
                    id: active.hint,
                    color: hexMuted,
                    title: active.label(language),
                    child: WorkspaceSelect<UnitView>(
                      label: localized(
                        language,
                        'Раздел аппарата',
                        'Unit section',
                      ),
                      value: active,
                      options: [
                        for (final view in options)
                          WorkspaceSelectOption(view, view.label(language)),
                      ],
                      onChanged: _select,
                    ),
                  ),
                  Expanded(
                    child: _body(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          if (active == UnitView.overview) ...[
                            ?portrait,
                            ?repository,
                          ],
                          body,
                          if (active == UnitView.settings) ...[
                            ?access,
                            ?delete,
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }
            return _body(
              DetailLayout(
                side: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    ?portrait,
                    ?repository,
                    WorkspaceSurface(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final view in options)
                            DetailLink(
                              label: view.label(language),
                              icon: view.icon,
                              hint: view.hint,
                              selected: active == view,
                              onPressed: () => _select(view),
                            ),
                          ?access,
                        ],
                      ),
                    ),
                    ?delete,
                  ],
                ),
                content: body,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _body(Widget child) => SingleChildScrollView(
    controller: _scroll,
    padding: const EdgeInsets.only(right: _scrollGutter),
    child: child,
  );

  Widget _repository(Unit unit, String language) => WorkspaceSurface(
    padding: const EdgeInsets.all(6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailLink(
          label: switch (_repo) {
            final repo? => _repositoryName(repo.repositoryUrl),
            null => localized(language, 'Репозиторий', 'Repository'),
          },
          icon: Icons.code,
          hint: 'repo',
          labelMaxLines: 1,
          onPressed: () => context.push('/registry/repo/${unit.repoUuid}'),
        ),
        if (_repo case final repo?)
          Padding(
            padding: const EdgeInsets.fromLTRB(36, 0, 10, 4),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: workspaceSecondary),
              child: Wrap(
                spacing: 6,
                children: [
                  Text(repoAccessLabel(language, repo.public)),
                  const Text('·'),
                  Text(pieceCount(language, repo.childUnitCount)),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _content(
    UnitView view,
    Unit unit,
    String language,
    double height, {
    required bool owned,
  }) {
    final paneHeight = height.clamp(300.0, 740.0).toDouble();
    return switch (view) {
      UnitView.overview => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _heading(localized(language, 'Состояние аппарата', 'Unit status')),
          UnitFacts(unit: unit, language: language),
          if (owned)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CatalogButton(
                label: localized(
                  language,
                  'Обновить до последнего тега',
                  'Update to latest tag',
                ),
                icon: Icons.system_update_alt,
                hint: 'update-firmware',
                busy: _firmwareRequest != null,
                onPressed:
                    _loading ||
                        _firmwareRequest != null ||
                        unit.firmwareStatus == 'RequestSent'
                    ? null
                    : () => _updateFirmware(unit.uuid),
              ),
            ),
        ],
      ),
      UnitView.io => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _heading(view.label(language)),
          UnitIoListPage(uuid: unit.uuid, scope: scaleTickMax, embedded: true),
        ],
      ),
      UnitView.environment => SizedBox(
        height: paneHeight,
        child: UnitEnvPanel(
          key: ValueKey(unit.uuid),
          uuid: unit.uuid,
          embedded: true,
        ),
      ),
      UnitView.logs => UnitLogPanel(
        key: ValueKey(unit.uuid),
        uuid: unit.uuid,
        heightLimit: paneHeight,
      ),
      UnitView.storage => SizedBox(
        height: paneHeight,
        child: UnitStoragePanel(
          key: ValueKey(unit.uuid),
          uuid: unit.uuid,
          embedded: true,
        ),
      ),
      UnitView.files => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _heading(view.label(language)),
          UnitFilesContent(key: ValueKey(unit.uuid), unit: unit),
        ],
      ),
      UnitView.settings => UnitSettingsPage(
        key: ValueKey(unit.uuid),
        uuid: unit.uuid,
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
    };
  }

  Widget _heading(String title) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );

  void _select(UnitView view) {
    if (_view == view) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _view = view);
    _resetScroll();
  }

  void _resetScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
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

  Future<void> _updateFirmware(String uuid) async {
    if (_firmwareRequest != null) return;
    final model = AppScope.of(context);
    final target = model.target;
    final userUuid = target?.userUuid;
    final request = Object();
    setState(() {
      _firmwareRequest = request;
      _failure = null;
    });
    bool current() =>
        mounted &&
        _firmwareRequest == request &&
        model.target == target &&
        model.target?.userUuid == userUuid;

    try {
      await model.requestUnitFirmwareUpdate(uuid);
      if (current()) await _load();
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (mounted && _firmwareRequest == request) {
        setState(() => _firmwareRequest = null);
      }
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
