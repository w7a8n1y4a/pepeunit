import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/network_view.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../../units/unit_read.dart';
import '../../units/unit_signal.dart';
import '../../units/unit_view.dart';
import '../code/code_modal.dart';
import '../hex_page.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'unit_access_page.dart';
import 'unit_panels.dart';
import 'unit_signals_page.dart';
import 'unit_pipe_pages.dart';
import 'units_chrome.dart';

/// Nodes of one unit. With [pickOutput] only its outputs are listed, and a tap
/// hands the output to [AppModel.finishPick] instead of opening the node.
/// [anyNode] keeps both directions in that pick, for a dashboard panel.
class UnitIoListPage extends StatefulWidget {
  const UnitIoListPage({
    required this.uuid,
    required this.scope,
    this.pickOutput = false,
    this.anyNode = false,
    this.embedded = false,
    super.key,
  });

  final String uuid;
  final int scope;
  final bool pickOutput;
  final bool anyNode;
  final bool embedded;

  @override
  State<UnitIoListPage> createState() => _UnitIoListPageState();
}

class _UnitIoListPageState extends State<UnitIoListPage>
    with PagedSearch<UnitIoListPage> {
  static const _directions = {'Input', 'Output'};

  final _types = {..._directions};
  List<UnitIo> _ios = const [];
  var _count = 0;
  var _query = '';

  bool get _outputsOnly => widget.pickOutput && !widget.anyNode;

  @override
  int scopeOf(UnitIoListPage widget) => widget.scope;

  @override
  void didUpdateWidget(UnitIoListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid == oldWidget.uuid &&
        widget.pickOutput == oldWidget.pickOutput &&
        widget.anyNode == oldWidget.anyNode) {
      return;
    }
    _query = '';
    _types
      ..clear()
      ..addAll(_directions);
    _ios = const [];
    _count = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) retune();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final limit = model.cappedLimit(catalogPageSize);
    final title = localized(language, 'Входы и выходы', 'Inputs and outputs');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (failure case final error?)
          CatalogError(language: language, error: error, retry: load),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (_count > 0 ||
            _query.isNotEmpty ||
            _types.length < _directions.length)
          CatalogToolbar(
            search: CatalogSearchField(
              label: localized(language, 'Поиск по топику', 'Search by topic'),
              value: _query,
              onChanged: (value) {
                _query = value;
                searchLater();
              },
            ),
            controls: [
              if (!_outputsOnly)
                for (final (type, label) in [
                  ('Input', localized(language, 'Входы', 'Inputs')),
                  ('Output', localized(language, 'Выходы', 'Outputs')),
                ])
                  CatalogButton(
                    label: label,
                    hint: 'io-direction',
                    selected: _types.contains(type),
                    icon: _types.contains(type)
                        ? Icons.check
                        : Icons.circle_outlined,
                    onPressed: () {
                      if (!_types.remove(type)) _types.add(type);
                      retune();
                    },
                  ),
            ],
            pagination: _count > limit
                ? CatalogPagination(
                    language: language,
                    offset: offset,
                    limit: limit,
                    count: _count,
                    busy: loading,
                    onStep: (direction) => step(
                      direction,
                      limit: limit,
                      count: _count,
                      capacity: limit,
                    ),
                  )
                : null,
          ),
        if (!loading && failure == null && _ios.isEmpty)
          Text(
            _outputsOnly && _query.isEmpty
                ? localized(language, 'Нет выходов', 'No outputs')
                : localized(language, 'Ничего не найдено', 'No results found'),
          ),
        for (final io in _ios) WorkspaceSurface(child: _row(io, language)),
      ],
    );
    if (widget.embedded) return content;
    return WorkspacePage(
      title: title,
      onBack: () => popOrHome(context),
      child: content,
    );
  }

  Widget _row(UnitIo io, String language) {
    final metadata = [
      unitIoTypeLabel(language, io.type),
      unitVisibilityLabel(language, io.visibility),
    ].join(' · ');
    void open() {
      if (widget.pickOutput) {
        _chooseOutput(io.uuid);
      } else {
        context.push('/units/${widget.uuid}/io/${io.uuid}');
      }
    }

    return HintTarget(
      id: 'unit-io',
      title: io.topic,
      color: unitIoTone(io.input),
      child: Semantics(
        label: io.topic,
        value: metadata,
        button: true,
        onTap: open,
        excludeSemantics: true,
        child: ListTile(
          key: ValueKey('io:${io.uuid}'),
          leading: SvgPicture.asset(
            unitIoIcon(io.input),
            width: 24,
            colorFilter: ColorFilter.mode(
              unitIoTone(io.input),
              BlendMode.srcIn,
            ),
          ),
          title: Text(io.topic),
          subtitle: Text(metadata),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: open,
        ),
      ),
    );
  }

  /// Gives the node to the screen that asked and closes this screen and the
  /// unit search under it. Opened without a pick, it just steps back.
  void _chooseOutput(String uuid) {
    final model = AppScope.of(context);
    final router = GoRouter.of(context);
    if (!model.pickOpen) {
      popOrHome(context);
      return;
    }
    model.finishPick(uuid);
    for (var step = 0; step < 2 && router.canPop(); step++) {
      router.pop();
    }
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    if (!_outputsOnly && _types.isEmpty) {
      return () {
        _ios = const [];
        _count = 0;
      };
    }
    final limit = model.cappedLimit(catalogPageSize);
    final types = _outputsOnly
        ? const ['Output']
        : _types.length == _directions.length
        ? null
        : _types.toList();
    final query = _query.trim();
    final page = query.isEmpty
        ? await model.listIos(
            offset: offset,
            limit: limit,
            unitUuid: widget.uuid,
            types: types,
          )
        : await model.searchIos(
            offset: offset,
            limit: limit,
            search: query,
            unitUuid: widget.uuid,
            types: types,
          );
    return () {
      _ios = page.ios;
      _count = page.count;
    };
  }
}

class UnitIoPage extends StatefulWidget {
  const UnitIoPage({
    required this.unitUuid,
    required this.uuid,
    this.editorExit,
    this.editorRouteKey,
    super.key,
  });

  final String unitUuid;
  final String uuid;
  final PipeEditorExit? editorExit;
  final ValueKey<String>? editorRouteKey;

  @override
  State<UnitIoPage> createState() => _UnitIoPageState();
}

enum _UnitIoView { overview, value, pipe, links, signals, access, settings }

class _UnitIoPageState extends State<UnitIoPage> {
  final _scroll = ScrollController();
  UnitIo? _io;
  int? _access;
  int? _links;
  String? _failure;
  var _loading = true;
  var _view = _UnitIoView.overview;
  var _revision = 0;
  (String?, String?, bool)? _session;

  final _localEditorExit = PipeEditorExit();
  PipeEditorExit get _editorExit => widget.editorExit ?? _localEditorExit;
  ValueKey<String> get _editorRouteKey =>
      widget.editorRouteKey ??
      ValueKey('/units/${widget.unitUuid}/io/${widget.uuid}');
  bool _settingsBusy = false;
  int _resourcesRevision = 0;
  List<UnitIoResourceWindow> _resources = const [];
  String? _resourceFailure;
  bool _resourceLoading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = AppScope.of(context).target;
    final session = (target?.url, target?.userUuid, target?.signedIn == true);
    if (session != _session) {
      _session = session;
      _reset();
    }
  }

  @override
  void didUpdateWidget(UnitIoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid != oldWidget.uuid) _reset();
  }

  void _reset() {
    _revision++;
    _io = null;
    _access = null;
    _links = null;
    _loading = true;
    _failure = null;
    _view = _UnitIoView.overview;
    _settingsBusy = false;
    _resourcesRevision++;
    _resources = const [];
    _resourceFailure = null;
    _resourceLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final io = _io;
    final title = io == null
        ? localized(language, 'Топик', 'Topic')
        : unitIoTypeLabel(language, io.type);
    final refresh = localized(language, 'Обновить', 'Refresh');
    return WorkspacePage(
      title: title,
      scrollable: false,
      onBack: () {
        final router = GoRouter.of(context);
        final route = router.routerDelegate.currentConfiguration.last;
        if (route is ImperativeRouteMatch && context.canPop()) {
          context.pop();
        } else {
          context.go('/units/${widget.unitUuid}?view=io');
        }
      },
      actions: [
        CatalogButton(
          label: refresh,
          icon: Icons.refresh,
          hint: 'card',
          onPressed: _loading || _settingsBusy ? null : _load,
        ),
      ],
      compactActions: [
        CatalogButton(
          label: refresh,
          icon: Icons.refresh,
          hint: 'card',
          iconOnly: true,
          onPressed: _loading || _settingsBusy ? null : _load,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure, retry: _load),
          if (io != null) Expanded(child: _detail(context, model, io)),
        ],
      ),
    );
  }

  Widget _detail(BuildContext context, AppModel model, UnitIo io) {
    final language = model.vault.language;
    final owned = unitOwnedBy(io.creatorUuid, model.target?.userUuid);
    final datapipe =
        owned && model.portraitOf(model.target?.url ?? '')?.datapipe != false;
    final signals =
        io.input &&
        model.signalScope != null &&
        canSignalInput(io, model.target?.userUuid);
    final access = owned && io.visibility == 'Private';
    final view = switch (_view) {
      _UnitIoView.settings when !owned => _UnitIoView.overview,
      _UnitIoView.pipe when !datapipe => _UnitIoView.overview,
      _UnitIoView.links when !io.input => _UnitIoView.overview,
      _UnitIoView.signals when !signals => _UnitIoView.overview,
      _UnitIoView.access when !access => _UnitIoView.overview,
      _ => _view,
    };
    final pages = [
      (
        view: _UnitIoView.overview,
        title: localized(language, 'Обзор', 'Overview'),
        icon: Icons.grid_view_outlined,
        hint: 'overview',
      ),
      (
        view: _UnitIoView.value,
        title: localized(language, 'Значение', 'Value'),
        icon: Icons.code,
        hint: 'value',
      ),
      if (datapipe)
        (
          view: _UnitIoView.pipe,
          title: 'DataPipe',
          icon: Icons.hub_outlined,
          hint: 'pipe',
        ),
      if (io.input)
        (
          view: _UnitIoView.links,
          title: localized(language, 'Связи', 'Links'),
          icon: Icons.link,
          hint: 'links',
        ),
      if (signals)
        (
          view: _UnitIoView.signals,
          title: localized(language, 'Сигналы', 'Signals'),
          icon: Icons.terminal,
          hint: 'signals',
        ),
      if (access)
        (
          view: _UnitIoView.access,
          title: localized(language, 'Доступы', 'Access'),
          icon: Icons.people_outline,
          hint: 'access',
        ),
      if (owned)
        (
          view: _UnitIoView.settings,
          title: localized(language, 'Настройки', 'Settings'),
          icon: Icons.settings_outlined,
          hint: 'settings',
        ),
    ];
    String? count(_UnitIoView section) => switch (section) {
      _UnitIoView.links => _links?.toString(),
      _UnitIoView.access => _access?.toString(),
      _ => null,
    };
    Widget? leading(_UnitIoView section, double size) =>
        section == _UnitIoView.pipe
        ? SvgPicture.asset(
            'assets/icons/objects/pipe.svg',
            width: size,
            height: size,
            colorFilter: const ColorFilter.mode(
              workspaceSecondary,
              BlendMode.srcIn,
            ),
          )
        : null;

    final content = switch (view) {
      _UnitIoView.overview => _overview(language, io, showPipe: datapipe),
      _UnitIoView.value => UnitIoValuePanel(io: io),
      _UnitIoView.pipe => UnitPipePage(
        key: ValueKey((_session, io.uuid)),
        uuid: io.uuid,
        initialIo: io,
        editorExit: _editorExit,
        editorRouteKey: _editorRouteKey,
        onChanged: _accept,
      ),
      _UnitIoView.links => UnitLinksPage(
        key: ValueKey((_session, io.uuid)),
        unitUuid: widget.unitUuid,
        uuid: io.uuid,
        embedded: true,
        onCountChanged: (value) => setState(() => _links = value),
      ),
      _UnitIoView.signals => UnitSignalsPage(
        key: ValueKey((_session, io.uuid)),
        unit: widget.unitUuid,
        input: io.uuid,
        tick: scaleTickMax,
        embedded: true,
      ),
      _UnitIoView.access => AccessPage(
        key: ValueKey((_session, io.uuid)),
        resourceUuid: io.uuid,
        resourceType: 'UnitIO',
        scope: scaleTickMax,
        path: '/units/${widget.unitUuid}/io/${io.uuid}/access',
        embedded: true,
        onCountChanged: (value) => setState(() => _access = value),
      ),
      _UnitIoView.settings => UnitIoSettingsPage(
        key: ValueKey((_session, io.uuid)),
        uuid: io.uuid,
        initialIo: io,
        onSaved: _accept,
        onSaving: (value) => setState(() => _settingsBusy = value),
      ),
    };
    final topic = WorkspaceSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          SvgPicture.asset(
            unitIoIcon(io.input),
            width: 28,
            height: 28,
            colorFilter: ColorFilter.mode(
              unitIoTone(io.input),
              BlendMode.srcIn,
            ),
          ),
          SelectableText(
            io.topic,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            unitVisibilityLabel(language, io.visibility),
            style: const TextStyle(color: workspaceSecondary),
          ),
          if (io.updated.isNotEmpty)
            Text(
              '${localized(language, 'Обновлён', 'Last updated')}\n'
              '${shortStamp(io.updated)} UTC',
              style: const TextStyle(color: workspaceSecondary),
            ),
        ],
      ),
    );
    final activePage = pages.firstWhere((page) => page.view == view);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 70) {
          return SingleChildScrollView(controller: _scroll, child: content);
        }
        if (constraints.maxWidth < detailSideMinWidth) {
          return Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HintTarget(
                id: activePage.hint,
                title: activePage.title,
                color: workspaceSecondary,
                child: WorkspaceSelect<_UnitIoView>(
                  key: const ValueKey('topic-section-select'),
                  label: localized(language, 'Раздел топика', 'Topic section'),
                  value: view,
                  options: [
                    for (final page in pages)
                      WorkspaceSelectOption(
                        page.view,
                        [page.title, ?count(page.view)].join(' · '),
                      ),
                  ],
                  onChanged: _settingsBusy ? null : _select,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  child: Column(
                    spacing: 12,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (view == _UnitIoView.overview) topic,
                      content,
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          controller: _scroll,
          child: DetailLayout(
            side: Column(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                topic,
                WorkspaceSurface(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final page in pages)
                        DetailLink(
                          label: page.title,
                          icon: page.icon,
                          leading: leading(page.view, 22),
                          hint: page.hint,
                          selected: view == page.view,
                          trailing: count(page.view),
                          onPressed: _settingsBusy
                              ? null
                              : () => _select(page.view),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            content: content,
          ),
        );
      },
    );
  }

  Future<void> _select(_UnitIoView view) async {
    if (_view == view || _settingsBusy) return;
    final session = _session;
    final uuid = widget.uuid;
    if (_view == _UnitIoView.pipe &&
        !await _editorExit.confirmRoute(_editorRouteKey)) {
      return;
    }
    if (!mounted || session != _session || uuid != widget.uuid) return;
    setState(() => _view = view);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Widget _overview(String language, UnitIo io, {required bool showPipe}) {
    final rawValue = ioValueGlance(io.state);
    final value = DetailSection(
      title: localized(language, 'Последнее значение', 'Latest value'),
      child: SelectableText(
        rawValue == '-' && (io.state ?? '').trim().isEmpty
            ? localized(language, 'Значения пока нет', 'No value yet')
            : rawValue,
        style: const TextStyle(fontFamily: 'JetBrains Mono'),
      ),
    );
    final yaml = showPipe ? io.pipeYml?.trim() ?? '' : '';
    final lines = yaml.split('\n').where((line) => line.trim().isNotEmpty);
    final scheme = DetailSection(
      title: yaml.isEmpty
          ? localized(language, 'Контракт топика', 'Topic contract')
          : localized(language, 'Схема DataPipe', 'DataPipe configuration'),
      child: yaml.isEmpty
          ? Text(
              localized(
                language,
                showPipe ? 'Схема ещё не настроена' : 'Схема недоступна',
                showPipe ? 'No configuration yet' : 'Schema unavailable',
              ),
              style: const TextStyle(color: workspaceSecondary),
            )
          : SelectionArea(
              child: Text(
                [...lines.take(5), if (lines.length > 5) '…'].join('\n'),
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'JetBrains Mono'),
              ),
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (io.lastMessageError case final error? when error.isNotEmpty)
          CatalogError(language: language, error: error),
        if (io.pipeError case final error? when showPipe && error.isNotEmpty)
          CatalogError(language: language, error: error),
        if (_resourceFailure case final error?)
          CatalogError(language: language, error: error, retry: _loadResources),
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth < 520
              ? Column(
                  spacing: 12,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [scheme, value],
                )
              : IntrinsicHeight(
                  child: Row(
                    spacing: 12,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: scheme),
                      Expanded(child: value),
                    ],
                  ),
                ),
        ),
        _resourceSummary(language, io),
      ],
    );
  }

  Widget _resourceSummary(String language, UnitIo io) {
    final requests = localized(language, 'запр./с', 'req/s');
    final bytes = localized(language, 'Б/с', 'B/s');
    final title = localized(language, 'Ресурсы топика', 'Topic resources');
    final latest = _resources.lastOrNull;
    return DetailSection(
      title: title,
      child: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_resourceLoading)
            const LinearProgressIndicator(minHeight: 2)
          else if (latest == null)
            Text(
              localized(language, 'Замеров пока нет', 'No measurements yet'),
              style: const TextStyle(color: workspaceSecondary),
            )
          else ...[
            Wrap(
              spacing: 22,
              runSpacing: 8,
              children: [
                Text(
                  '${latest.requestsPerSecond.toStringAsFixed(2)} $requests',
                ),
                Text('${latest.bytesPerSecond.toStringAsFixed(2)} $bytes'),
                Text('DataPipe +${byteText(latest.dataPipeBytes, language)}'),
              ],
            ),
            Text(
              '${shortStamp(latest.start)} — ${shortStamp(latest.end)} UTC',
              style: const TextStyle(color: workspaceSecondary),
            ),
            if (_resources.length > 1)
              CatalogButton(
                label: localized(language, 'Все замеры', 'All measurements'),
                icon: Icons.insights_outlined,
                hint: 'button-io-resources',
                onPressed: () => showCodeText(
                  context,
                  title: title,
                  color: unitIoTone(io.input),
                  text: [
                    for (final row in _resources.reversed)
                      '${shortStamp(row.start)} — ${shortStamp(row.end)} UTC\n'
                          '${row.requestsPerSecond.toStringAsFixed(2)} $requests · '
                          '${row.bytesPerSecond.toStringAsFixed(2)} $bytes\n'
                          'DataPipe +${byteText(row.dataPipeBytes, language)}',
                  ].join('\n\n'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _loadResources() async {
    final model = AppScope.of(context);
    final revision = ++_resourcesRevision;
    setState(() {
      _resourceLoading = true;
      _resourceFailure = null;
    });
    try {
      final rows = (await model.unitIoResources(widget.uuid)).toList()
        ..sort((a, b) => a.end.compareTo(b.end));
      if (!mounted || revision != _resourcesRevision) return;
      setState(() => _resources = rows);
    } catch (error) {
      if (!mounted || revision != _resourcesRevision) return;
      setState(() => _resourceFailure = '$error');
    } finally {
      if (mounted && revision == _resourcesRevision) {
        setState(() => _resourceLoading = false);
      }
    }
  }

  void _accept(UnitIo io) {
    final revision = ++_revision;
    final refreshCounts =
        _io?.visibility != io.visibility ||
        (io.input && _links == null) ||
        (io.visibility == 'Private' && _access == null);
    setState(() {
      _io = io;
      _loading = false;
      _failure = null;
    });
    if (refreshCounts) {
      unawaited(_loadCounts(AppScope.of(context), io, revision));
    }
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final revision = ++_revision;
    final uuid = widget.uuid;
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final io = await model.readUnitIo(uuid);
      if (!mounted || revision != _revision) return;
      setState(() {
        _io = io;
        _loading = false;
      });
      unawaited(_loadCounts(model, io, revision));
      unawaited(_loadResources());
    } catch (error) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  Future<void> _loadCounts(AppModel model, UnitIo io, int revision) async {
    final previousLinks = _links;
    final previousAccess = _access;
    Future<int?> links() async {
      if (!io.input) return null;
      try {
        return (await loadUnitLinks(model, widget.uuid)).length;
      } catch (_) {
        return null;
      }
    }

    Future<int?> access() async {
      if (io.visibility != 'Private' ||
          !unitOwnedBy(io.creatorUuid, model.target?.userUuid)) {
        return null;
      }
      try {
        final page = await model.accessGrants(
          resourceUuid: widget.uuid,
          resourceType: 'UnitIO',
          offset: 0,
          limit: 1,
        );
        return page.count;
      } catch (_) {
        return null;
      }
    }

    final counts = await Future.wait([links(), access()]);
    if (!mounted || revision != _revision || _io?.visibility != io.visibility) {
      return;
    }
    setState(() {
      if (_links == previousLinks) _links = counts[0];
      if (_access == previousAccess) _access = counts[1];
    });
  }
}

class UnitIoSettingsPage extends StatefulWidget {
  const UnitIoSettingsPage({
    required this.uuid,
    this.initialIo,
    this.onSaved,
    this.onSaving,
    super.key,
  });

  final String uuid;
  final UnitIo? initialIo;
  final ValueChanged<UnitIo>? onSaved;
  final ValueChanged<bool>? onSaving;

  @override
  State<UnitIoSettingsPage> createState() => _UnitIoSettingsPageState();
}

class _UnitIoSettingsPageState extends State<UnitIoSettingsPage> {
  UnitIo? _io;
  String? _pendingVisibility;
  bool? _pendingRewrite;
  String? _failure;
  bool _loading = true;

  bool get _busy => _pendingVisibility != null || _pendingRewrite != null;

  @override
  void initState() {
    super.initState();
    _io = widget.initialIo;
    _loading = _io == null;
    if (_loading) _loadAfterLayout();
  }

  @override
  void didUpdateWidget(UnitIoSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid != oldWidget.uuid) {
      _io = widget.initialIo;
      _loading = _io == null;
      _pendingVisibility = null;
      _pendingRewrite = null;
      _failure = null;
      if (_loading) _loadAfterLayout();
    } else if (!_busy && widget.initialIo != oldWidget.initialIo) {
      _io = widget.initialIo;
    }
  }

  void _loadAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final io = _io;
    final visibility = localized(language, 'Видимость', 'Visibility');
    final rewrite = localized(
      language,
      'Разрешить перезапись входа',
      'Allow overwriting the input',
    );
    final canEdit =
        io != null &&
        model.signedIn &&
        (io.creatorUuid.isEmpty ||
            unitOwnedBy(io.creatorUuid, model.target?.userUuid));
    final title = localized(language, 'Настройки узла', 'Node settings');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (_failure case final failure?)
          CatalogError(
            language: language,
            error: failure,
            retry: io == null ? _load : null,
          ),
        if (_loading || _busy) const LinearProgressIndicator(minHeight: 2),
        if (io != null) ...[
          DetailSection(
            title: visibility,
            child: HintTarget(
              id: 'node-visibility',
              title: visibility,
              color: unitIoTone(io.input),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final level in unitVisibilities)
                    CatalogButton(
                      selected:
                          (_pendingVisibility ??
                              (io.visibility.isEmpty
                                  ? 'Private'
                                  : io.visibility)) ==
                          level,
                      label: unitVisibilityLabel(language, level),
                      busy: _pendingVisibility == level,
                      onPressed: canEdit && !_busy
                          ? () => _save(visibility: level)
                          : null,
                    ),
                ],
              ),
            ),
          ),
          if (io.input)
            WorkspaceSurface(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: HintTarget(
                id: 'node-rewrite',
                title: rewrite,
                color: unitIoTone(true),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(rewrite),
                  value: _pendingRewrite ?? io.rewritable,
                  activeThumbColor: addColor,
                  activeTrackColor: addColor.withValues(alpha: 0.28),
                  onChanged: canEdit && !_busy
                      ? (value) => _save(rewrite: value)
                      : null,
                ),
              ),
            ),
        ],
      ],
    );
    if (widget.initialIo != null) return content;
    return WorkspacePage(
      title: title,
      subtitle: io?.topic.isNotEmpty == true ? io!.topic : null,
      maxWidth: 720,
      onBack: () => popOrHome(context),
      child: content,
    );
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    final session = (
      model.target?.url,
      model.target?.userUuid,
      model.target?.token,
    );
    bool current() =>
        mounted &&
        widget.uuid == uuid &&
        session ==
            (model.target?.url, model.target?.userUuid, model.target?.token);

    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final io = await model.readUnitIo(uuid);
      if (current()) setState(() => _io = io);
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (current()) setState(() => _loading = false);
    }
  }

  Future<void> _save({String? visibility, bool? rewrite}) async {
    final io = _io;
    if (_busy || io == null) return;
    if (visibility != null &&
            visibility == (io.visibility.isEmpty ? 'Private' : io.visibility) ||
        rewrite != null && (!io.input || rewrite == io.rewritable)) {
      return;
    }
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    final session = (
      model.target?.url,
      model.target?.userUuid,
      model.target?.token,
    );
    bool current() =>
        mounted &&
        widget.uuid == uuid &&
        session ==
            (model.target?.url, model.target?.userUuid, model.target?.token);

    setState(() {
      _pendingVisibility = visibility;
      _pendingRewrite = rewrite;
      _failure = null;
    });
    widget.onSaving?.call(true);
    try {
      final saved = await model.updateUnitIo(uuid, {
        'visibility_level': ?visibility,
        'is_rewritable_input': ?rewrite,
      });
      if (current()) {
        setState(() => _io = saved);
        widget.onSaved?.call(saved);
      }
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (current()) {
        setState(() {
          _pendingVisibility = null;
          _pendingRewrite = null;
        });
        widget.onSaving?.call(false);
      }
    }
  }
}

/// One link of an input: the unit it reads from and the output it reads.
typedef UnitLink = ({Unit unit, UnitIo io});

/// Every output linked to [inputUuid], with the unit that owns it.
Future<List<UnitLink>> loadUnitLinks(AppModel model, String inputUuid) async {
  final links = <UnitLink>[];
  var offset = 0;
  final limit = model.pageLimit;
  while (true) {
    final page = await model.listUnits(
      offset: offset,
      limit: limit,
      query: UnitQuery()..owner = 'all',
      inputUuid: inputUuid,
      includeIos: true,
    );
    for (final unit in page.units) {
      for (final io in unit.ios) {
        links.add((unit: unit, io: io));
      }
    }
    offset += page.units.length;
    if (page.units.isEmpty || offset >= page.count) break;
  }
  return links;
}

class UnitLinksPage extends StatefulWidget {
  const UnitLinksPage({
    required this.unitUuid,
    required this.uuid,
    this.embedded = false,
    this.onCountChanged,
    super.key,
  });

  final String unitUuid;
  final String uuid;

  final bool embedded;
  final ValueChanged<int>? onCountChanged;

  @override
  State<UnitLinksPage> createState() => _UnitLinksPageState();
}

class _UnitLinksPageState extends State<UnitLinksPage> {
  List<UnitLink> _links = const [];
  String? _failure;
  var _open = false;
  var _loading = true;
  var _adding = false;

  /// Output uuid of the link being deleted.
  String? _deleting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    if (widget.embedded) return _content(language);
    final wide = hexWide(MediaQuery.sizeOf(context));
    final ids = ['add', for (final link in _links) 'link:${link.io.uuid}'];
    final placed = cardBoard(ids, wide: wide);
    final mixed = Color.lerp(unitsColor, unitOutputColor, 0.5)!;
    final slots = <HexSlot>[
      for (final slot in placed)
        if (slot.id == 'back')
          backSlot(language, q: slot.q, r: slot.r)
        else if (slot.id == 'add')
          HexSlot(
            id: 'add',
            title: localized(language, 'Добавить', 'Add'),
            color: unitLinkColor,
            busy: _loading || _adding,
            q: slot.q,
            r: slot.r,
            icon: 'assets/icons/actions/plus.svg',
          )
        else
          _linkSlot(slot, mixed),
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: _tap);
  }

  Widget _content(String language) {
    final busy = _loading || _adding || _deleting != null;
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failure case final failure?)
          CatalogError(language: language, error: failure, retry: _load),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        DetailSection(
          title: localized(language, 'Связи входа', 'Input links'),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: CatalogButton(
              label: localized(
                language,
                'Подключить выход',
                'Connect an output',
              ),
              icon: Icons.add,
              hint: 'topic-link-add',
              primary: true,
              busy: _adding,
              onPressed: busy ? null : _add,
            ),
          ),
        ),
        if (!_loading && _links.isEmpty)
          Text(
            localized(
              language,
              'Подключённых выходов нет',
              'No connected outputs',
            ),
          ),
        for (final link in _links)
          WorkspaceSurface(
            child: ListTile(
              title: Text(link.unit.name),
              subtitle: Text(link.io.topic),
              trailing: CatalogButton(
                label: localized(language, 'Удалить связь', 'Remove link'),
                icon: Icons.link_off,
                hint: 'topic-link-remove',
                iconOnly: true,
                primary: true,
                danger: true,
                busy: _deleting == link.io.uuid,
                onPressed: busy ? null : () => _delete(link),
              ),
            ),
          ),
      ],
    );
  }

  /// The unit name above, the output topic below, the borders of both colors.
  HexSlot _linkSlot(BoardSlot slot, Color mixed) {
    final link = _find(slot.id);
    return HexSlot(
      id: slot.id,
      title: link?.unit.name ?? '',
      footer: link?.io.topic,
      color: mixed,
      rim: unitLinkRim(),
      busy: link != null && link.io.uuid == _deleting,
      q: slot.q,
      r: slot.r,
      icon: 'assets/icons/sections/micro.svg',
    );
  }

  UnitLink? _find(String id) {
    final uuid = id.startsWith('link:') ? id.substring(5) : id;
    for (final link in _links) {
      if (link.io.uuid == uuid) return link;
    }
    return null;
  }

  Future<void> _tap(String id) async {
    if (id == 'back') {
      popOrHome(context);
      return;
    }
    if (id == 'error') {
      setState(() => _open = true);
      return;
    }
    if (id == 'add') {
      await _add();
      return;
    }
    final link = _find(id);
    if (link != null) await _delete(link);
  }

  Future<void> _add() async {
    if (_adding) return;
    final output = await openPick<String>(context, '/units/pick?outputs=1');
    if (output == null || !mounted) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final url = model.target?.url;
    final token = model.target?.token;
    setState(() {
      _adding = true;
      _failure = null;
      _open = false;
    });
    try {
      final result = await model.checkLinkCompatibility(
        outputUuid: output,
        inputUuid: widget.uuid,
      );
      if (!mounted) return;
      final path = result.path.isEmpty ? r'$' : result.path.join('.');
      if (!result.compatible) {
        final reason = _compatibilityIssue(result.issue);
        throw LocalFailure(
          'Выход и вход несовместимы. $path — ${reason.$1}.',
          'Output and input are incompatible. $path — ${reason.$2}.',
        );
      }
      if (result.dependsOnValue) {
        setState(() => _adding = false);
        final confirmed = await showCodeText(
          context,
          title: localized(
            language,
            'Условная совместимость',
            'Conditional compatibility',
          ),
          color: unitLinkColor,
          text: localized(
            language,
            'Вход примет только подходящие значения поля $path.',
            'The input accepts only matching values at $path.',
          ),
          confirmLabel: localized(language, 'Связать', 'Link'),
        );
        if (!confirmed || !mounted) return;
        setState(() => _adding = true);
      }
      if (model.target?.url != url || model.target?.token != token) return;
      await model.createIoLink(outputUuid: output, inputUuid: widget.uuid);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  (String, String) _compatibilityIssue(String? issue) => switch (issue) {
    'type' => ('разные типы', 'different types'),
    'nullable' => ('вход не принимает null', 'the input rejects null'),
    'unit' => ('разные единицы измерения', 'different units of measurement'),
    'range' => ('разные диапазоны', 'different ranges'),
    'length' => ('разные ограничения длины', 'different length limits'),
    'required_field' => (
      'нет обязательного поля',
      'a required field is missing',
    ),
    'extra_field' => ('лишнее поле', 'an extra field is present'),
    'variant' => ('несовместимые варианты', 'incompatible variants'),
    'enum' => ('разные наборы значений', 'different allowed values'),
    _ => ('проверьте контракт поля', 'check the field contract'),
  };

  /// A tap on a link asks the backend to remove it. A refusal is shown in the
  /// error cell and the link stays.
  Future<void> _delete(UnitLink link) async {
    if (_deleting != null || _adding) return;
    setState(() {
      _deleting = link.io.uuid;
      _failure = null;
      _open = false;
    });
    try {
      await AppScope.of(context)
          .deleteIoLink(outputUuid: link.io.uuid, inputUuid: widget.uuid);
      if (!mounted) return;
      setState(() => _deleting = null);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _deleting = null;
        _failure = '$error';
      });
    }
  }

  Future<void> _load() async {
    try {
      final links = await loadUnitLinks(AppScope.of(context), widget.uuid);
      if (!mounted) return;
      setState(() {
        _links = links;
        _loading = false;
        _failure = null;
      });
      widget.onCountChanged?.call(links.length);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}

class UnitPipeDataPage extends StatefulWidget {
  const UnitPipeDataPage({
    required this.uuid,
    required this.scope,
    this.initialType,
    super.key,
  });

  final String uuid;
  final int scope;
  final String? initialType;

  @override
  State<UnitPipeDataPage> createState() => _UnitPipeDataPageState();
}

class _UnitPipeDataPageState extends State<UnitPipeDataPage> {
  late String _type = pipePolicies.contains(widget.initialType)
      ? widget.initialType!
      : 'LastValue';
  var _offset = 0;
  var _count = 0;
  List<PipeRow> _rows = const [];
  String? _failure;
  var _open = false;
  var _loading = true;
  var _ticket = 0;

  Color get _tone => unitPipeColor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(UnitPipeDataPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scope == oldWidget.scope) return;
    _offset = 0;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final limit = AppScope.of(context).cappedLimit(headPageLimit(widget.scope));
    final board = listBoard(
      tick: widget.scope,
      head: const ['filter', 'window'],
      ids: [for (var i = 0; i < _rows.length; i++) '$i'],
      prefix: 'row:',
      total: _count,
      wide: wide,
    );
    final slots = <HexSlot>[
      for (final slot in board.slots)
        switch (slot.id) {
          'back' => backSlot(language, q: slot.q, r: slot.r),
          'filter' => HexSlot(
            id: 'filter',
            title: localized(language, 'Политика', 'Policy'),
            color: _tone,
            q: slot.q,
            r: slot.r,
            tappable: false,
            body: ChoiceWords(
              choices: [
                for (final type in pipePolicies) (id: type, label: type),
              ],
              selected: (id) => _type == id,
              onTap: (id) {
                setState(() {
                  _type = id;
                  _offset = 0;
                });
                _load();
              },
            ),
          ),
          'window' => HexSlot(
            id: 'window',
            title: localized(language, 'Страница', 'Page'),
            color: _tone,
            busy: _loading,
            q: slot.q,
            r: slot.r,
            body: UnitWindow(
              language: language,
              offset: _offset,
              limit: limit,
              count: _count,
              capacity: AppScope.of(context)
                  .pageCapacity(headPageLimit(scaleTickMax)),
              onStep: (direction) {
                final next = pageShift(
                  direction: direction,
                  offset: _offset,
                  limit: limit,
                  count: _count,
                  capacity: AppScope.of(context)
                      .pageCapacity(headPageLimit(scaleTickMax)),
                );
                if (next == null) return;
                setState(() => _offset = next);
                _load();
              },
            ),
          ),
          _ => HexSlot(
            id: slot.id,
            title: _rowTitle(slot.id),
            footer: _rowTime(slot.id),
            color: _tone,
            q: slot.q,
            r: slot.r,
            tappable: false,
          ),
        },
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(
      slots: slots,
      onTap: (id) {
        if (id == 'back') popOrHome(context);
        if (id == 'error') setState(() => _open = true);
      },
      list: true,
    );
  }

  String _rowTitle(String id) {
    final index = int.tryParse(id.startsWith('row:') ? id.substring(4) : '');
    if (index == null || index < 0 || index >= _rows.length) return '';
    return _rows[index].text;
  }

  String? _rowTime(String id) {
    final index = int.tryParse(id.startsWith('row:') ? id.substring(4) : '');
    if (index == null || index < 0 || index >= _rows.length) return null;
    return shortStamp(_rows[index].time);
  }

  Future<void> _load() async {
    if (!mounted) return;
    final ticket = ++_ticket;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final page = await AppScope.of(context).pipeData(
        uuid: widget.uuid,
        type: _type,
        offset: _offset,
        limit: AppScope.of(context).cappedLimit(headPageLimit(widget.scope)),
      );
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _rows = page.rows;
        _count = page.count;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}
