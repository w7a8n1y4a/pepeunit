import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../workspace/app_shell.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'dashboard_canvas.dart';
import 'dashboard_tile_editor.dart';
import 'dashboards_chrome.dart';
import 'panel_visualization.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({required this.uuid, super.key});

  final String uuid;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final _canvas = GlobalKey<DashboardCanvasState>();
  final _schemas = <String, DashboardSourceSchema>{};
  final _schemaRequests = <String, Future<DashboardSourceSchema?>>{};
  Dashboard? _dashboard;
  Dashboard? _draft;
  Dashboard? _seriesBoard;
  Map<String, List<DashboardSeries>> _series = const {};
  String? _failure;
  String? _dataFailure;
  Timer? _timer;
  DateTime? _from;
  DateTime? _to;
  (String?, String?, bool)? _session;
  int _boardRequest = 0;
  int _dataRequest = 0;
  int _generation = 0;
  bool _loading = true;
  bool _saving = false;
  bool _reading = false;
  bool _standaloneFullscreen = false;

  Dashboard? get _visible => _draft ?? _dashboard;
  bool get _busy => _loading || _saving;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = AppScope.of(context).target;
    final session = (target?.url, target?.userUuid, target?.signedIn == true);
    if (_session == session) return;
    _session = session;
    _reset();
  }

  @override
  void didUpdateWidget(DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uuid != widget.uuid) _reset();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _reset() {
    _timer?.cancel();
    _generation++;
    _boardRequest++;
    _dataRequest++;
    _dashboard = null;
    _draft = null;
    _seriesBoard = null;
    _series = const {};
    _schemas.clear();
    _schemaRequests.clear();
    _failure = null;
    _dataFailure = null;
    _from = null;
    _to = null;
    _loading = true;
    _reading = false;
    _saving = false;
    _standaloneFullscreen = false;
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) _load();
    });
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final request = ++_boardRequest;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      if (!model.signedIn) {
        throw const LocalFailure('Нет входа', 'Not signed in');
      }
      final dashboard = await model.readDashboard(widget.uuid);
      if (!mounted || request != _boardRequest) return;
      _show(dashboard);
    } catch (error) {
      if (mounted && request == _boardRequest) {
        setState(() => _failure = '$error');
      }
    } finally {
      if (mounted && request == _boardRequest) {
        setState(() => _loading = false);
      }
    }
  }

  void _show(Dashboard dashboard) {
    setState(() {
      _dashboard = dashboard;
      _draft = null;
    });
    final uuids = {
      for (final tile in dashboard.tiles)
        for (final source in tile.sources) source.unitIoUuid,
    };
    _inspectBoard(uuids);
    _scheduleRefresh();
    _readData(replace: true);
  }

  void _scheduleRefresh() {
    _timer?.cancel();
    final dashboard = _visible;
    if (dashboard == null) return;
    if (dashboard.refreshSeconds > 0 && dashboard.tiles.isNotEmpty) {
      _timer = Timer.periodic(Duration(seconds: dashboard.refreshSeconds), (_) {
        if (mounted && (ModalRoute.isCurrentOf(context) ?? true)) _readData();
      });
    }
  }

  Future<void> _inspectBoard(Set<String> uuids) async {
    final generation = _generation;
    final pending = uuids.where((uuid) => !_schemas.containsKey(uuid)).toList();
    for (var start = 0; start < pending.length; start += 4) {
      if (!mounted || generation != _generation) return;
      await Future.wait(pending.skip(start).take(4).map(_inspect));
    }
  }

  Future<DashboardSourceSchema?> _inspect(String uuid) {
    final cached = _schemas[uuid];
    if (cached != null) return Future.value(cached);
    return _schemaRequests.putIfAbsent(uuid, () async {
      final model = AppScope.of(context);
      final generation = _generation;
      try {
        final schema = await model.inspectDashboardSource(uuid);
        if (!mounted || generation != _generation) return null;
        setState(() => _schemas[uuid] = schema);
        return schema;
      } catch (_) {
        return null;
      } finally {
        if (generation == _generation) _schemaRequests.remove(uuid);
      }
    });
  }

  Future<void> _readData({bool replace = false}) async {
    final dashboard = _visible;
    if (dashboard == null || (!replace && _reading)) return;
    final preview = _draft != null;
    final request = ++_dataRequest;
    if (dashboard.tiles.isEmpty) {
      setState(() {
        _reading = false;
        _dataFailure = null;
        _seriesBoard = null;
        _series = const {};
      });
      return;
    }
    final to = DateTime.now().toUtc();
    final from = to.subtract(Duration(seconds: dashboard.timeRangeSeconds));
    setState(() {
      _reading = true;
      _dataFailure = null;
    });
    try {
      final model = AppScope.of(context);
      final data = await (preview
          ? model.previewDashboardData(
              dashboard.uuid,
              tiles: dashboard.tiles,
              timeRangeSeconds: dashboard.timeRangeSeconds,
              from: from,
              to: to,
            )
          : model.dashboardData(dashboard.uuid, from: from, to: to));
      if (!mounted || request != _dataRequest) return;
      setState(() {
        _seriesBoard = dashboard;
        _series = data;
        _from = from;
        _to = to;
      });
    } catch (error) {
      if (mounted && request == _dataRequest) {
        setState(() => _dataFailure = '$error');
      }
    } finally {
      if (mounted && request == _dataRequest) {
        setState(() => _reading = false);
      }
    }
  }

  Future<void> _save(Dashboard dashboard) async {
    if (_saving) return;
    final generation = _generation;
    setState(() {
      _draft = dashboard;
      _failure = null;
      _saving = true;
    });
    try {
      final saved = await AppScope.of(context).saveDashboard(dashboard);
      if (!mounted || generation != _generation) return;
      _show(saved);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failure = error is ApiException && error.status == 409
            ? const LocalFailure(
                'Панель изменена в другой вкладке. Отмените этот черновик и загрузите панель заново.',
                'The dashboard was changed in another tab. Cancel this draft and reload the dashboard.',
              ).toString()
            : '$error';
      });
    } finally {
      if (mounted && generation == _generation) setState(() => _saving = false);
    }
  }

  void _back() {
    if (_saving) return;
    if (_draft != null) {
      setState(() {
        _draft = null;
        _failure = null;
      });
      _scheduleRefresh();
      _readData(replace: true);
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/dashboards/search');
    }
  }

  void _setPreferences({int? range, int? refresh}) {
    final board = _visible;
    if (board == null || _busy) return;
    if ((range ?? board.timeRangeSeconds) == board.timeRangeSeconds &&
        (refresh ?? board.refreshSeconds) == board.refreshSeconds) {
      return;
    }
    final changed = board.copyWith(
      timeRangeSeconds: range,
      refreshSeconds: refresh,
    );
    if (_draft == null) {
      _save(changed);
    } else {
      setState(() => _draft = changed);
      _scheduleRefresh();
      if (changed.timeRangeSeconds != board.timeRangeSeconds) {
        _readData(replace: true);
      }
    }
  }

  Future<void> _tileEditor([DashboardPanel? existing]) async {
    final board = _visible;
    if (board == null ||
        _busy ||
        (existing == null && board.tiles.length >= 32)) {
      return;
    }
    final generation = _generation;
    final model = AppScope.of(context);
    final result = await showDialog<DashboardTileEdit>(
      context: context,
      builder: (context) => DashboardTileEditor(
        model: model,
        language: model.vault.language,
        panel: existing,
        position: existing == null
            ? nextDashboardTile(
                board.tiles,
                viewportAspectRatio: _canvas.currentState?.aspectRatio,
              )
            : (x: existing.x, y: existing.y, w: existing.w, h: existing.h),
        inspect: _inspect,
        sourceNames: {
          for (final series
              in _series[existing?.uuid] ?? const <DashboardSeries>[])
            series.unitIoUuid: series.name,
        },
        preview: (tile) => _DashboardTilePreview(
          tile: tile,
          language: model.vault.language,
          read: (draft) async {
            if (!mounted || generation != _generation) {
              throw const LocalFailure(
                'Сеанс изменился',
                'The session changed',
              );
            }
            final to = DateTime.now().toUtc();
            final from = to.subtract(Duration(seconds: board.timeRangeSeconds));
            final data = await model.previewDashboardData(
              board.uuid,
              tiles: [draft],
              timeRangeSeconds: board.timeRangeSeconds,
              from: from,
              to: to,
            );
            return (series: data[draft.uuid] ?? const [], from: from, to: to);
          },
          render: (tile, data) => _visualization(
            tile,
            model.vault.language,
            data.series,
            start: data.from,
            end: data.to,
          ),
        ),
      ),
    );
    if (!mounted || generation != _generation || result == null) return;
    final current = _visible;
    if (current == null) return;
    final tile = result.tile;
    final changed = current.copyWith(
      tiles: [
        for (final currentTile in current.tiles)
          if (currentTile.uuid != existing?.uuid)
            currentTile
          else if (!result.remove && tile != null)
            tile,
        if (existing == null && tile != null) tile,
      ],
    );
    if (_draft == null) {
      await _save(changed);
    } else {
      setState(() => _draft = changed);
      _scheduleRefresh();
      _readData(replace: true);
    }
  }

  void _place(String uuid, DashboardTileGeometry position) {
    final draft = _draft;
    if (draft == null || _saving) return;
    setState(() {
      _draft = draft.copyWith(
        tiles: [
          for (final tile in draft.tiles)
            if (tile.uuid == uuid)
              tile.copyWith(
                x: position.x,
                y: position.y,
                w: position.w,
                h: position.h,
              )
            else
              tile,
        ],
      );
    });
  }

  DashboardTileContent _chart(DashboardPanel tile, String language) {
    final displayed = _seriesBoard;
    final prior = displayed?.tiles
        .where((item) => item.uuid == tile.uuid)
        .firstOrNull;
    final matching =
        displayed?.timeRangeSeconds == _visible?.timeRangeSeconds &&
        prior != null &&
        _sameTileData(tile, prior);
    if (_reading && !matching) {
      return const DashboardTileContent(
        Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final visualization = _visualization(
      tile,
      language,
      matching ? _series[tile.uuid] ?? const [] : const [],
      start: matching ? _from : null,
      end: matching ? _to : null,
      showNotice: false,
    );
    return DashboardTileContent(
      visualization,
      notice: visualization.buildNotice(context),
    );
  }

  PanelVisualization _visualization(
    DashboardPanel tile,
    String language,
    List<DashboardSeries> data, {
    DateTime? start,
    DateTime? end,
    bool showNotice = true,
  }) {
    final sources = {
      for (final source in tile.sources) source.unitIoUuid: source,
    };
    final series = [
      for (final item in data)
        if (sources.containsKey(item.unitIoUuid))
          switch (_schemas[item.unitIoUuid]) {
            final schema? => item.withSchema(
              schema,
              fieldPath: sources[item.unitIoUuid]?.fieldPath,
            ),
            null => item,
          },
    ];
    return PanelVisualization(
      key: ValueKey(tile.uuid),
      type: tile.type,
      statistic: tile.statistic,
      showTime: tile.showTime,
      showSource: tile.showSource,
      showNotice: showNotice,
      colors: tile.colors,
      series: series,
      language: language,
      unit: tile.unit,
      minimum: tile.min,
      maximum: tile.max,
      start: start,
      end: end,
    );
  }

  bool get _fullscreen =>
      WorkspaceFullscreen.maybeOf(context)?.active ?? _standaloneFullscreen;

  void _toggleFullscreen() {
    final fullscreen = WorkspaceFullscreen.maybeOf(context);
    if (fullscreen != null) {
      fullscreen.onChanged(!fullscreen.active);
    } else {
      setState(() => _standaloneFullscreen = !_standaloneFullscreen);
    }
  }

  void _openDelete() {
    if (_busy) return;
    if (_fullscreen) _toggleFullscreen();
    context.push('/dashboards/${Uri.encodeComponent(widget.uuid)}/delete');
  }

  List<Widget> _actions(Dashboard board, String language, double width) {
    final draft = _draft;
    final compact = width < (language == 'ru' ? 870 : 800);
    if (draft != null) {
      return [
        CatalogButton(
          label: localized(language, 'Отмена', 'Cancel'),
          icon: Icons.close,
          hint: 'button-close',
          iconOnly: compact,
          danger: true,
          onPressed: _saving ? null : _back,
        ),
        CatalogButton(
          label: localized(language, 'Готово', 'Done'),
          icon: Icons.check,
          hint: 'save-layout',
          iconOnly: compact,
          primary: true,
          busy: _saving,
          onPressed: _saving ? null : () => _save(draft),
        ),
      ];
    }
    return [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 132),
        child: CatalogButton(
          label: localized(language, 'Изменить', 'Edit'),
          icon: Icons.edit_outlined,
          hint: 'edit-layout',
          iconOnly: compact,
          onPressed: _busy ? null : () => setState(() => _draft = board),
        ),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 165),
        child: CatalogButton(
          label: localized(language, 'Добавить график', 'Add a chart'),
          icon: Icons.add,
          hint: 'panels',
          iconOnly: compact,
          primary: true,
          onPressed: _busy || board.tiles.length >= 32 ? null : _tileEditor,
        ),
      ),
      if (GoRouter.maybeOf(context) != null) _dashboardSettings(language),
    ];
  }

  Widget _dashboardSettings(String language) => DashboardMenu(
    alignment: AlignmentDirectional.bottomEnd,
    items: [
      MenuItemButton(
        style: dashboardMenuItemStyle(danger: true),
        leadingIcon: const Icon(Icons.delete_outline),
        onPressed: _busy ? null : _openDelete,
        child: Text(localized(language, 'Удалить дашборд', 'Delete dashboard')),
      ),
    ],
    builder: (_, controller, _) => CatalogButton(
      label: localized(language, 'Настройки дашборда', 'Dashboard settings'),
      icon: Icons.settings_outlined,
      iconOnly: true,
      hint: 'dashboard-actions',
      onPressed: _busy
          ? null
          : () => controller.isOpen ? controller.close() : controller.open(),
    ),
  );

  List<Widget> _canvasActions(
    Dashboard board,
    String language,
    bool fullscreen,
  ) {
    final hasTiles = board.tiles.isNotEmpty;
    return [
      CatalogButton(
        label: localized(language, 'К центру', 'Go to center'),
        icon: Icons.my_location,
        hint: 'dashboard-center',
        iconOnly: true,
        onPressed: hasTiles ? () => _canvas.currentState?.centerTiles() : null,
      ),
      CatalogButton(
        label: localized(language, 'Уменьшить', 'Zoom out'),
        icon: Icons.remove,
        hint: 'dashboard-zoom-out',
        iconOnly: true,
        onPressed: hasTiles ? () => _canvas.currentState?.zoomOut() : null,
      ),
      CatalogButton(
        label: localized(language, 'Увеличить', 'Zoom in'),
        icon: Icons.add,
        hint: 'dashboard-zoom-in',
        iconOnly: true,
        onPressed: hasTiles ? () => _canvas.currentState?.zoomIn() : null,
      ),
      CatalogButton(
        label: localized(
          language,
          'Вписать графики в экран',
          'Fit charts to screen',
        ),
        icon: Icons.fit_screen_outlined,
        hint: 'fit-charts',
        iconOnly: true,
        onPressed: hasTiles ? () => _canvas.currentState?.fitTiles() : null,
      ),
      CatalogButton(
        label: fullscreen
            ? localized(
                language,
                'Выйти из полноэкранного режима',
                'Exit fullscreen',
              )
            : localized(language, 'На весь экран', 'Fullscreen'),
        icon: fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
        hint: 'dashboard-fullscreen',
        iconOnly: true,
        onPressed: _toggleFullscreen,
      ),
    ];
  }

  Widget _dashboardCanvas(Dashboard board, String language, bool fullscreen) {
    final actions = _canvasActions(board, language, fullscreen);
    const actionSize = 44.0;
    const spacing = 4.0;
    return LayoutBuilder(
      builder: (context, bounds) {
        final actionsPerRow =
            ((bounds.maxWidth + spacing) / (actionSize + spacing))
                .floor()
                .clamp(1, actions.length);
        final rows = (actions.length / actionsPerRow).ceil();
        return Stack(
          fit: StackFit.expand,
          children: [
            DashboardCanvas(
              key: _canvas,
              tiles: board.tiles,
              language: language,
              editing: _draft != null && !_saving,
              tileBuilder: (tile) => _chart(tile, language),
              onPlacement: _place,
              onEdit: _tileEditor,
              bottomInset: rows * (actionSize + spacing),
            ),
            PositionedDirectional(
              start: 0,
              end: 0,
              bottom: 0,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: spacing,
                runSpacing: spacing,
                children: actions,
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final board = _visible;
    final fullscreen = _fullscreen;
    return PopScope(
      canPop: !fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) _toggleFullscreen();
      },
      child: SafeArea(
        left: fullscreen,
        top: fullscreen,
        right: fullscreen,
        bottom: false,
        child: _workspace(board, language, fullscreen: fullscreen),
      ),
    );
  }

  Widget _workspace(
    Dashboard? board,
    String language, {
    required bool fullscreen,
  }) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final inlineTiming = width >= 940;
      final timing = board == null
          ? null
          : DashboardTimingControls(
              language: language,
              range: board.timeRangeSeconds,
              refreshSeconds: board.refreshSeconds,
              onRange: _busy ? null : (value) => _setPreferences(range: value),
              onInterval: _busy
                  ? null
                  : (value) => _setPreferences(refresh: value),
              onRefresh: _busy || _reading
                  ? null
                  : _draft == null
                  ? _load
                  : _readData,
              tight: width < 405,
              iconOnlyRefresh: width < 310,
            );
      return WorkspacePage(
        title: board?.name ?? localized(language, 'Панель', 'Dashboard'),
        titleStyle: TextStyle(fontSize: width < 560 ? 28 : 32),
        matchBottomInset: true,
        maxWidth: double.infinity,
        scrollable: false,
        selectable: false,
        dense: true,
        onBack: fullscreen ? _toggleFullscreen : _back,
        actions: [
          if (inlineTiming) ?timing,
          if (board != null) ..._actions(board, language, width),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            if (!inlineTiming && timing != null)
              Align(alignment: AlignmentDirectional.centerStart, child: timing),
            if (_failure case final failure?)
              CatalogError(
                language: language,
                error: failure,
                retry: board == null ? _load : null,
              ),
            if (_dataFailure case final failure?)
              CatalogError(
                language: language,
                error: failure,
                retry: _readData,
              ),
            if (_loading || _saving)
              const LinearProgressIndicator(minHeight: 2),
            if (board != null)
              Expanded(child: _dashboardCanvas(board, language, fullscreen)),
          ],
        ),
      );
    },
  );
}

bool _sameTileData(DashboardPanel a, DashboardPanel b) {
  if (a.statistic != b.statistic || a.sources.length != b.sources.length) {
    return false;
  }
  return a.sources.indexed.every((entry) {
    final (index, current) = entry;
    final previous = b.sources[index];
    return current.unitIoUuid == previous.unitIoUuid &&
        current.fieldPath == previous.fieldPath &&
        current.lastOnly == previous.lastOnly;
  });
}

typedef _TilePreviewData = ({
  List<DashboardSeries> series,
  DateTime from,
  DateTime to,
});

class _DashboardTilePreview extends StatefulWidget {
  const _DashboardTilePreview({
    required this.tile,
    required this.language,
    required this.read,
    required this.render,
  });

  final DashboardPanel tile;
  final String language;
  final Future<_TilePreviewData> Function(DashboardPanel) read;
  final Widget Function(DashboardPanel, _TilePreviewData) render;

  @override
  State<_DashboardTilePreview> createState() => _DashboardTilePreviewState();
}

class _DashboardTilePreviewState extends State<_DashboardTilePreview> {
  int _request = 0;
  Timer? _debounce;
  _TilePreviewData? _data;
  String? _failure;

  @override
  void initState() {
    super.initState();
    _queueRead();
  }

  @override
  void didUpdateWidget(_DashboardTilePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final same = _sameTileData(oldWidget.tile, widget.tile);
    if (!same) _data = null;
    if (!same || oldWidget.tile.type != widget.tile.type) _queueRead();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _queueRead() {
    _debounce?.cancel();
    _failure = null;
    final request = ++_request;
    final tile = widget.tile;
    _debounce = Timer(const Duration(milliseconds: 180), () async {
      try {
        final data = await widget.read(tile);
        if (mounted && request == _request) setState(() => _data = data);
      } catch (error) {
        if (mounted && request == _request) setState(() => _failure = '$error');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_failure case final failure?) {
      return Align(
        alignment: Alignment.topCenter,
        child: CatalogError(
          language: widget.language,
          error: failure,
          retry: () => setState(_queueRead),
        ),
      );
    }
    if (_data case final data?) return widget.render(widget.tile, data);
    return const Center(child: CircularProgressIndicator(strokeWidth: 2));
  }
}

class DashboardDeletePage extends StatefulWidget {
  const DashboardDeletePage({required this.uuid, super.key});

  final String uuid;

  @override
  State<DashboardDeletePage> createState() => _DashboardDeletePageState();
}

class _DashboardDeletePageState extends State<DashboardDeletePage> {
  String? _failure;
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final label = localized(language, 'Удалить дашборд', 'Delete dashboard');
    return WorkspacePage(
      title: label,
      onBack: _busy
          ? null
          : () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/dashboards/${widget.uuid}');
              }
            },
      maxWidth: 720,
      child: WorkspaceSurface(
        isError: true,
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 14,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localized(
                language,
                'Будут удалены дашборд, его графики и связи этих графиков с узлами.',
                'The dashboard, its panels, and their node links will be removed.',
              ),
            ),
            if (_failure case final failure?)
              CatalogError(language: language, error: failure),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            CatalogButton(
              hint: 'confirm',
              label: label,
              icon: Icons.delete_outline,
              primary: true,
              danger: true,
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
      await AppScope.of(context).deleteDashboard(widget.uuid);
      if (mounted) context.go('/dashboards/search');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }
}
