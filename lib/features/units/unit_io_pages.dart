import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard_control_values.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../../units/code_format.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../code/code_highlight.dart';
import '../code/code_modal.dart';
import '../code/code_view.dart';
import '../hex_page.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'unit_access_page.dart';
import 'unit_connection.dart';
import 'unit_io_send_panel.dart';
import 'unit_panels.dart';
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
        for (final io in _ios) WorkspaceSurface(child: _row(io, model)),
      ],
    );
    if (widget.embedded) return content;
    return WorkspacePage(
      title: title,
      onBack: () => popOrHome(context),
      child: content,
    );
  }

  Widget _row(UnitIo io, AppModel model) {
    final language = model.vault.language;
    final type = unitIoTypeLabel(language, io.type);
    final visibility = unitVisibilityLabel(language, io.visibility);
    final tone = WorkspaceStatusTone.fromVisibility(io.visibility);
    void open() {
      if (widget.pickOutput) {
        _chooseOutput(io.uuid);
      } else {
        context.push('/units/${widget.uuid}/io/${io.uuid}');
      }
    }

    final topic = HintTarget(
      id: 'unit-io',
      title: io.topic,
      color: unitIoTone(io.input),
      child: Semantics(
        label: io.topic,
        value: '$type · $visibility',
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
          subtitle: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$type · '),
                TextSpan(
                  text: visibility,
                  style: TextStyle(color: tone.color),
                ),
              ],
            ),
          ),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: open,
        ),
      ),
    );
    if (widget.pickOutput ||
        !model.dataPipeEnabled ||
        !unitOwnedBy(io.creatorUuid, model.target?.userUuid)) {
      return topic;
    }
    return LayoutBuilder(
      builder: (context, bounds) => Row(
        children: [
          Expanded(child: topic),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: CatalogButton(
              label: 'DataPipe',
              icon: Icons.storage_outlined,
              iconOnly: bounds.maxWidth < 355,
              hint: 'topic-datapipe',
              selected: io.pipeActive,
              selectedColor: unitPipeColor,
              onPressed: () async {
                await context.push(
                  '/units/${widget.uuid}/io/${io.uuid}?view=pipe',
                );
                if (mounted) await load();
              },
            ),
          ),
        ],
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
    this.openPipe = false,
    super.key,
  });

  final String unitUuid;
  final String uuid;
  final PipeEditorExit? editorExit;
  final ValueKey<String>? editorRouteKey;
  final bool openPipe;

  @override
  State<UnitIoPage> createState() => _UnitIoPageState();
}

enum _UnitIoView {
  overview,
  value,
  typing,
  send,
  pipe,
  links,
  access,
  settings,
}

class _UnitIoPageState extends State<UnitIoPage> {
  final _scroll = ScrollController();
  UnitIo? _io;
  int? _access;
  int? _links;
  var _linksRevision = 0;
  String? _failure;
  var _loading = true;
  var _view = _UnitIoView.overview;
  var _revision = 0;
  var _schemaRevision = 0;
  var _schemaLoading = true;
  UnitIoSchema? _schema;
  String? _schemaFailure;
  (String?, String?, bool)? _session;

  final _localEditorExit = PipeEditorExit();
  PipeEditorExit get _editorExit => widget.editorExit ?? _localEditorExit;
  ValueKey<String> get _editorRouteKey =>
      widget.editorRouteKey ??
      ValueKey('/units/${widget.unitUuid}/io/${widget.uuid}');
  bool _settingsBusy = false;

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
    if (widget.uuid != oldWidget.uuid) {
      _reset();
    } else if (widget.openPipe != oldWidget.openPipe) {
      _view = widget.openPipe ? _UnitIoView.pipe : _UnitIoView.overview;
    }
  }

  void _reset() {
    _revision++;
    _schemaRevision++;
    _io = null;
    _access = null;
    _links = null;
    _loading = true;
    _failure = null;
    _view = widget.openPipe ? _UnitIoView.pipe : _UnitIoView.overview;
    _settingsBusy = false;
    _schemaLoading = true;
    _schema = null;
    _schemaFailure = null;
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
    final access = owned && io.visibility == 'Private';
    final send =
        model.signedIn &&
        io.topic != firmwareUpdateInputTopic &&
        canDashboardControlInput(io, model.target?.userUuid);
    final schema = _schema;
    final view = switch (_view) {
      _UnitIoView.send when !send => _UnitIoView.overview,
      _UnitIoView.settings when !owned => _UnitIoView.overview,
      _UnitIoView.pipe when !datapipe => _UnitIoView.overview,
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
      (
        view: _UnitIoView.typing,
        title: localized(language, 'Типизация', 'Type'),
        icon: Icons.data_object_outlined,
        hint: 'typing',
      ),
      if (send)
        (
          view: _UnitIoView.send,
          title: localized(language, 'Отправка', 'Send'),
          icon: Icons.send_outlined,
          hint: 'send',
        ),
      if (datapipe)
        (
          view: _UnitIoView.pipe,
          title: 'DataPipe',
          icon: Icons.hub_outlined,
          hint: 'pipe',
        ),
      (
        view: _UnitIoView.links,
        title: localized(language, 'Связи', 'Links'),
        icon: Icons.link,
        hint: 'links',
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

    Widget content({Widget? overviewTopic}) => switch (view) {
      _UnitIoView.overview => _overview(
        language,
        io,
        showPipe: datapipe,
        topic: overviewTopic,
      ),
      _UnitIoView.value => UnitIoValuePanel(io: io),
      _UnitIoView.typing => _typing(language, io),
      _UnitIoView.send =>
        schema == null
            ? DetailSection(
                title: localized(
                  language,
                  'Сообщение на вход',
                  'Input message',
                ),
                child: _schemaStatus(language),
              )
            : UnitIoSendPanel(
                key: ValueKey((_session, io.uuid, schema.yaml)),
                io: io,
                schema: schema,
              ),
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
        topic: io,
        embedded: true,
        onCountChanged: (value) => setState(() {
          _links = value;
          _linksRevision++;
        }),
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
          WorkspaceStatus(
            label: unitVisibilityLabel(language, io.visibility),
            tone: WorkspaceStatusTone.fromVisibility(io.visibility),
            compact: true,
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
          return _viewport(view, content());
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
              Expanded(child: _viewport(view, content(overviewTopic: topic))),
            ],
          );
        }
        return DetailLayout(
          side: SingleChildScrollView(
            primary: false,
            child: Column(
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
          ),
          content: _viewport(view, content()),
        );
      },
    );
  }

  Widget _viewport(_UnitIoView view, Widget child) => switch (view) {
    _UnitIoView.overview ||
    _UnitIoView.value ||
    _UnitIoView.typing ||
    _UnitIoView.send => Align(
      alignment: AlignmentDirectional.topStart,
      child: child,
    ),
    _ => SingleChildScrollView(controller: _scroll, child: child),
  };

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

  Widget _overview(
    String language,
    UnitIo io, {
    required bool showPipe,
    Widget? topic,
  }) {
    final rawValue = io.state ?? '';
    final json = prettyJson(rawValue);
    final value = DetailSection(
      title: localized(language, 'Последнее значение', 'Latest value'),
      fit: true,
      child: rawValue.trim().isEmpty
          ? Text(localized(language, 'Значения пока нет', 'No value yet'))
          : _preview(
              json ?? rawValue,
              json == null ? CodeLanguage.plain : CodeLanguage.json,
            ),
    );
    final schema = _schema;
    final contract = DetailSection(
      title: localized(language, 'Контракт топика', 'Topic contract'),
      fit: true,
      child: schema == null
          ? _schemaStatus(language)
          : _preview(schema.yaml, CodeLanguage.yaml),
    );
    final details = [
      ?topic,
      if (io.lastMessageError case final error? when error.isNotEmpty)
        CatalogError(language: language, error: error),
      if (io.pipeError case final error? when showPipe && error.isNotEmpty)
        CatalogError(language: language, error: error),
    ];
    const gap = 12.0;
    return LayoutBuilder(
      builder: (context, pane) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: min(gap, pane.maxHeight / 8),
        children: [
          if (details.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: pane.maxHeight * .42),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: details,
                ),
              ),
            ),
          Flexible(
            child: LayoutBuilder(
              builder: (context, cards) {
                final height = cards.maxHeight;
                final spacing = min(gap, height / 8);
                final minimumCardHeight =
                    44 + MediaQuery.textScalerOf(context).scale(45);
                if (height < 2 * minimumCardHeight + spacing) {
                  return SingleChildScrollView(
                    primary: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: gap,
                      children: [
                        for (final panel in [value, contract])
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: minimumCardHeight + 20,
                            ),
                            child: panel,
                          ),
                      ],
                    ),
                  );
                }
                // Keep room for the contract when the latest value is long.
                final contractRoom = min(
                  max(120.0, minimumCardHeight),
                  (height - spacing) / 2,
                );
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: height - spacing - contractRoom,
                      ),
                      child: value,
                    ),
                    Flexible(child: contract),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview(String text, CodeLanguage language) => LayoutBuilder(
    builder: (context, bounds) {
      final layout = CodeLayout.of(
        context,
        text: text,
        fontSize: 15,
        width: max(1, bounds.maxWidth - codeBarRoom),
      );
      return SizedBox(
        height: min(bounds.maxHeight, layout.total.ceilToDouble()),
        child: CodeView(layout: layout, language: language),
      );
    },
  );

  Widget _typing(String language, UnitIo io) {
    final title = localized(language, 'Тип данных', 'Data type');
    final yaml = _schema?.valueTypeYaml;
    if (yaml == null) {
      return DetailSection(title: title, child: _schemaStatus(language));
    }
    return CodeModal(
      embedded: true,
      fitText: true,
      title: title,
      color: unitIoTone(io.input),
      minFont: 15,
      minCodeFont: 14,
      text: yaml,
      copy: () => yaml,
      body: (_, layout) =>
          CodeView(layout: layout!, language: CodeLanguage.yaml),
    );
  }

  Widget _schemaStatus(String language) {
    if (_schemaLoading) return const LinearProgressIndicator(minHeight: 2);
    if (_schemaFailure case final error?) {
      return CatalogError(language: language, error: error, retry: _loadSchema);
    }
    return Text(
      localized(
        language,
        'Инстанс пока не передаёт схему топика.',
        'The instance does not provide the topic schema yet.',
      ),
      style: const TextStyle(color: workspaceSecondary),
    );
  }

  Future<void> _loadSchema() async {
    final model = AppScope.of(context);
    final revision = ++_schemaRevision;
    final uuid = widget.uuid;
    setState(() {
      _schemaLoading = true;
      _schema = null;
      _schemaFailure = null;
    });
    try {
      final schema = await model.readUnitIoSchema(uuid);
      if (!mounted || revision != _schemaRevision) return;
      setState(() {
        _schemaLoading = false;
        _schema = schema;
      });
    } catch (error) {
      if (!mounted || revision != _schemaRevision) return;
      setState(() {
        _schemaLoading = false;
        _schemaFailure = '$error';
      });
    }
  }

  void _accept(UnitIo io) {
    final revision = ++_revision;
    final refreshCounts =
        _io?.visibility != io.visibility ||
        _links == null ||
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
      unawaited(_loadSchema());
    } catch (error) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  Future<void> _loadCounts(AppModel model, UnitIo io, int revision) async {
    final linksRevision = _linksRevision;
    final previousAccess = _access;
    Future<int?> links() async {
      try {
        if (io.input) return (await _loadIncomingLinks(model, io.uuid)).length;
        final page = await model.listLinkedInputs(io.uuid, offset: 0, limit: 1);
        return page.count;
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
      if (_linksRevision == linksRevision) _links = counts[0];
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
    final title = localized(language, 'Настройки топика', 'Topic settings');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (widget.initialIo != null)
          Text(title, style: Theme.of(context).textTheme.titleLarge),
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
                      selectedColor: WorkspaceStatusTone.fromVisibility(level)
                          .color,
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

typedef _UnitLink = ({String unitName, UnitIo io});

/// Every output linked to [inputUuid], with the unit that owns it.
Future<List<_UnitLink>> _loadIncomingLinks(
  AppModel model,
  String inputUuid,
) async {
  final links = <_UnitLink>[];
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
        links.add((unitName: unit.name, io: io));
      }
    }
    offset += page.units.length;
    if (page.units.isEmpty || offset >= page.count) break;
  }
  return links;
}

Future<List<_UnitLink>> _loadOutgoingLinks(
  AppModel model,
  String outputUuid,
) async {
  final links = <_UnitLink>[];
  final names = <String, String>{};
  var offset = 0;
  final limit = model.cappedLimit(100);
  while (true) {
    final page = await model.listLinkedInputs(
      outputUuid,
      offset: offset,
      limit: limit,
    );
    final missing = {
      for (final io in page.ios)
        if (!names.containsKey(io.unitUuid) && io.unitUuid.isNotEmpty)
          io.unitUuid,
    };
    if (missing.isNotEmpty) {
      final visible = await model
          .visibleUnitNames(missing)
          .onError((_, _) => const {});
      for (final uuid in missing) {
        names[uuid] = visible[uuid] ?? uuid;
      }
    }
    for (final io in page.ios) {
      links.add((unitName: names[io.unitUuid] ?? io.unitUuid, io: io));
    }
    offset += page.ios.length;
    if (page.ios.isEmpty || offset >= page.count) break;
  }
  return links;
}

class UnitLinksPage extends StatefulWidget {
  const UnitLinksPage({
    required this.unitUuid,
    required this.uuid,
    this.embedded = false,
    this.onCountChanged,
    this.topic,
    super.key,
  });

  final String unitUuid;
  final String uuid;
  final UnitIo? topic;

  final bool embedded;
  final ValueChanged<int>? onCountChanged;

  @override
  State<UnitLinksPage> createState() => _UnitLinksPageState();
}

class _UnitLinksPageState extends State<UnitLinksPage> {
  late UnitIo? _topic = widget.topic;
  List<_UnitLink> _links = const [];
  String? _failure;
  var _open = false;
  var _loading = true;
  var _adding = false;
  var _loadRequest = 0;

  /// Remote endpoint of the link being deleted.
  String? _deleting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    if (widget.embedded) return _content(language);
    final wide = hexWide(MediaQuery.sizeOf(context));
    final ids = [
      if (_topic != null) 'add',
      for (final link in _links) 'link:${link.io.uuid}',
    ];
    final placed = cardBoard(ids, wide: wide);
    final remoteColor = unitIoTone(_topic?.input == false);
    final mixed = Color.lerp(unitsColor, remoteColor, 0.5)!;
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
    final input = _topic?.input == true;
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failure case final failure?)
          CatalogError(language: language, error: failure, retry: _load),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_topic != null)
          DetailSection(
            title: input
                ? localized(language, 'Связи входа', 'Input links')
                : localized(language, 'Связи выхода', 'Output links'),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: CatalogButton(
                label: input
                    ? localized(
                        language,
                        'Подключить выход',
                        'Connect an output',
                      )
                    : localized(
                        language,
                        'Подключить к входу',
                        'Connect to an input',
                      ),
                icon: Icons.add,
                hint: 'topic-link-add',
                primary: true,
                onPressed: _adding || _deleting != null ? null : _add,
              ),
            ),
          ),
        if (!_loading && _failure == null && _links.isEmpty)
          Text(
            input
                ? localized(
                    language,
                    'Подключённых выходов нет',
                    'No connected outputs',
                  )
                : localized(
                    language,
                    'Подключённых входов нет',
                    'No connected inputs',
                  ),
          ),
        for (final link in _links)
          WorkspaceSurface(
            child: ListTile(
              title: Text(link.unitName),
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

  /// The linked unit name above, its topic below, the borders of both colors.
  HexSlot _linkSlot(BoardSlot slot, Color mixed) {
    final link = _find(slot.id);
    return HexSlot(
      id: slot.id,
      title: link?.unitName ?? '',
      footer: link?.io.topic,
      color: mixed,
      rim: unitLinkRim(),
      busy: link != null && link.io.uuid == _deleting,
      q: slot.q,
      r: slot.r,
      icon: 'assets/icons/sections/micro.svg',
    );
  }

  _UnitLink? _find(String id) {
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
    final topic = _topic;
    if (_adding || _deleting != null || topic == null) return;
    setState(() {
      _adding = true;
      _failure = null;
      _open = false;
    });
    try {
      final added = await showUnitConnection(context, fixed: topic);
      if (added && mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  /// A tap on a link asks the backend to remove it. A refusal is shown in the
  /// error cell and the link stays.
  Future<void> _delete(_UnitLink link) async {
    final topic = _topic;
    if (_deleting != null || _adding || topic == null) return;
    setState(() {
      _deleting = link.io.uuid;
      _failure = null;
      _open = false;
    });
    try {
      await AppScope.of(context).deleteIoLink(
        outputUuid: topic.input ? link.io.uuid : topic.uuid,
        inputUuid: topic.input ? topic.uuid : link.io.uuid,
      );
      if (!mounted) return;
      setState(() {
        _links = [
          for (final item in _links)
            if (item.io.uuid != link.io.uuid) item,
        ];
      });
      widget.onCountChanged?.call(_links.length);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _deleting = null);
    }
  }

  Future<void> _load() async {
    final request = ++_loadRequest;
    final model = AppScope.of(context);
    try {
      final topic = _topic ?? await model.readUnitIo(widget.uuid);
      if (!mounted || request != _loadRequest) return;
      final links = await (topic.input
          ? _loadIncomingLinks(model, topic.uuid)
          : _loadOutgoingLinks(model, topic.uuid));
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _topic = topic;
        _links = links;
        _loading = false;
        _failure = null;
      });
      widget.onCountChanged?.call(links.length);
    } catch (error) {
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}
