import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard_control_values.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../registry/repo.dart';
import '../../units/code_format.dart';
import '../../units/unit.dart';
import '../code/code_highlight.dart';
import '../code/code_modal.dart';
import '../code/code_view.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/detail_tabs.dart';
import '../workspace/workspace_page.dart';
import 'unit_access_page.dart';
import 'unit_connection.dart';
import 'unit_io_links.dart';
import 'unit_io_send_panel.dart';
import 'unit_io_settings_page.dart';
import 'unit_links_page.dart';
import 'unit_panels.dart';
import 'unit_pipe_pages.dart';
import 'units_chrome.dart';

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
    if (!owned && model.federationApiAvailable) {
      return DetailSection(
        title: unitIoTypeLabel(language, io.type),
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(io.topic),
            SelectableText(io.uuid),
            if (io.input)
              CatalogButton(
                label: localized(language, 'Связать топики', 'Connect topics'),
                icon: Icons.link,
                hint: 'connect-topic',
                onPressed: () => showUnitConnection(context, fixed: io),
              ),
          ],
        ),
      );
    }
    final datapipe =
        owned && model.portraitOf(model.target?.url ?? '')?.datapipe != false;
    final access =
        !model.federationApiAvailable && owned && io.visibility == 'Private';
    final send =
        model.signedIn &&
        io.topic != firmwareUpdateInputTopic &&
        canDashboardControlInput(
          io,
          model.target?.userUuid,
          shared: !model.federationApiAvailable,
        );
    final schema = _schema;
    final view = switch (_view) {
      _UnitIoView.send when !send => _UnitIoView.overview,
      _UnitIoView.settings when !owned => _UnitIoView.overview,
      _UnitIoView.pipe when !datapipe => _UnitIoView.overview,
      _UnitIoView.access when !access => _UnitIoView.overview,
      _ => _view,
    };
    final navigation = DetailTabs(
      label: localized(language, 'Раздел топика', 'Topic section'),
      value: view,
      tabs: [
        DetailTab(
          value: _UnitIoView.overview,
          label: localized(language, 'Обзор', 'Overview'),
          icon: Icons.grid_view_outlined,
          hint: 'overview',
        ),
        DetailTab(
          value: _UnitIoView.value,
          label: localized(language, 'Значение', 'Value'),
          icon: Icons.code,
          hint: 'value',
        ),
        DetailTab(
          value: _UnitIoView.typing,
          label: localized(language, 'Типизация', 'Type'),
          icon: Icons.data_object_outlined,
          hint: 'typing',
        ),
        if (send)
          DetailTab(
            value: _UnitIoView.send,
            label: localized(language, 'Отправка', 'Send'),
            icon: Icons.send_outlined,
            hint: 'send',
          ),
        if (datapipe)
          DetailTab(
            value: _UnitIoView.pipe,
            label: 'DataPipe',
            icon: Icons.hub_outlined,
            hint: 'pipe',
            leading: SvgPicture.asset(
              'assets/icons/objects/pipe.svg',
              width: 22,
              height: 22,
              colorFilter: const ColorFilter.mode(
                workspaceSecondary,
                BlendMode.srcIn,
              ),
            ),
          ),
        if (!model.federationApiAvailable)
          DetailTab(
            value: _UnitIoView.links,
            label: localized(language, 'Связи', 'Links'),
            icon: Icons.link,
            hint: 'links',
            caption: _links?.toString(),
          ),
        if (access)
          DetailTab(
            value: _UnitIoView.access,
            label: localized(language, 'Доступы', 'Access'),
            icon: Icons.people_outline,
            hint: 'access',
            caption: _access?.toString(),
          ),
        if (owned && (!model.federationApiAvailable || io.input))
          DetailTab(
            value: _UnitIoView.settings,
            label: localized(language, 'Настройки', 'Settings'),
            icon: Icons.settings_outlined,
            hint: 'settings',
          ),
      ],
      onChanged: _settingsBusy ? null : _select,
    );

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
          if (!model.federationApiAvailable)
            WorkspaceStatusText(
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
    final nestedScroll = switch (view) {
      _UnitIoView.overview ||
      _UnitIoView.value ||
      _UnitIoView.typing ||
      _UnitIoView.send => true,
      _ => false,
    };
    return DetailViewport(
      controller: _scroll,
      scrollContent: !nestedScroll,
      compactNavigation: navigation.selector(
        key: const ValueKey('topic-section-select'),
        hintColor: workspaceSecondary,
      ),
      side: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [topic, navigation.sidebar()],
      ),
      content: (context, bounds, compact) {
        final body = content(
          overviewTopic: compact && bounds.maxHeight >= 70 ? topic : null,
        );
        return nestedScroll
            ? Align(alignment: AlignmentDirectional.topStart, child: body)
            : body;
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
      if (!model.federationApiAvailable ||
          unitOwnedBy(io.creatorUuid, model.target?.userUuid)) {
        unawaited(_loadSchema());
      }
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
      if (model.federationApiAvailable) return null;
      try {
        return await UnitIoLinks(model, io).count();
      } catch (_) {
        return null;
      }
    }

    Future<int?> access() async {
      if (model.federationApiAvailable ||
          io.visibility != 'Private' ||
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
