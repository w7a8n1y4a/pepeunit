import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'dashboard_canvas.dart';
import 'dashboard_tile_editor.dart';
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

  Dashboard? get _visible => _draft ?? _dashboard;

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
    if (board == null || _saving) return;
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
        _saving ||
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

  Widget _chart(DashboardPanel tile, String language) {
    final displayed = _seriesBoard;
    final prior = displayed?.tiles
        .where((item) => item.uuid == tile.uuid)
        .firstOrNull;
    final matching =
        displayed?.timeRangeSeconds == _visible?.timeRangeSeconds &&
        prior != null &&
        _sameTileData(tile, prior);
    if (_reading && !matching) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    return _visualization(
      tile,
      language,
      matching ? _series[tile.uuid] ?? const [] : const [],
      start: matching ? _from : null,
      end: matching ? _to : null,
    );
  }

  Widget _visualization(
    DashboardPanel tile,
    String language,
    List<DashboardSeries> data, {
    DateTime? start,
    DateTime? end,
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
      series: series,
      language: language,
      unit: tile.unit,
      minimum: tile.min,
      maximum: tile.max,
      start: start,
      end: end,
    );
  }

  final _fullscreen = OverlayPortalController();

  void _toggleFullscreen() {
    setState(_fullscreen.toggle);
    _canvas.currentState?.fitTiles();
  }

  List<Widget> _actions(String language, double width) {
    final board = _visible;
    final draft = _draft;
    if (board == null) return const [];
    final compact = width < (language == 'ru' ? 870 : 800);
    Widget command(CatalogButton button, double maxWidth) => ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: button,
    );
    return [
      if (draft != null) ...[
        if (width >= 390)
          command(
            CatalogButton(
              label: localized(language, 'Отмена', 'Cancel'),
              icon: Icons.close,
              hint: 'button-close',
              iconOnly: width < 1140,
              onPressed: _saving ? null : _back,
            ),
            110,
          ),
        command(
          CatalogButton(
            label: localized(language, 'Готово', 'Done'),
            icon: Icons.check,
            hint: 'save-layout',
            iconOnly: compact,
            primary: true,
            busy: _saving,
            onPressed: _saving ? null : () => _save(draft),
          ),
          105,
        ),
      ] else
        command(
          CatalogButton(
            label: localized(language, 'Изменить', 'Edit'),
            icon: Icons.edit_outlined,
            hint: 'edit-layout',
            iconOnly: compact,
            onPressed: _saving ? null : () => setState(() => _draft = board),
          ),
          width < 880 ? 92 : 127,
        ),
      command(
        CatalogButton(
          label: localized(language, 'Добавить график', 'Add a chart'),
          icon: Icons.add,
          hint: 'panels',
          iconOnly: compact || (draft != null && width < 1000),
          primary: draft == null,
          onPressed: _saving || board.tiles.length >= 32 ? null : _tileEditor,
        ),
        width < 880 ? 148 : 195,
      ),
    ];
  }

  List<Widget> _toolbar(
    Dashboard board,
    String language,
    double width, {
    required bool fullscreen,
  }) {
    final periods = {
      60,
      300,
      900,
      3600,
      21600,
      86400,
      604800,
      2592000,
      7776000,
      board.timeRangeSeconds,
    }.toList()..sort();
    final refreshes = {0, 5, 15, 30, 60, 300, board.refreshSeconds}.toList()
      ..sort();
    final period = localized(language, 'Период', 'Time range');
    final refresh = localized(language, 'Автообновление', 'Auto-refresh');
    final explicitTiming = width >= 690;
    final wide = width >= 1000;
    final fitInMenu = width < 450;
    final fit = localized(
      language,
      'Вписать графики в экран',
      'Fit charts to screen',
    );
    final fitAction = board.tiles.isEmpty
        ? null
        : () => _canvas.currentState?.fitTiles();
    final refreshAction = _saving || _loading || _reading
        ? null
        : _draft == null
        ? _load
        : _readData;
    String refreshLabel(int seconds) => seconds == 0
        ? localized(language, 'Выкл.', 'Off')
        : _duration(seconds, language);
    return [
      if (explicitTiming) ...[
        SizedBox(
          width: wide ? 152 : 115,
          child: WorkspaceSelect<int>(
            label: period,
            value: board.timeRangeSeconds,
            options: [
              for (final interval in periods)
                WorkspaceSelectOption(
                  interval,
                  '${wide ? period : localized(language, 'Период', 'Range')} · ${_duration(interval, language)}',
                ),
            ],
            onChanged: _saving
                ? null
                : (value) => _setPreferences(range: value),
          ),
        ),
        SizedBox(
          width: wide ? 186 : 130,
          child: WorkspaceSelect<int>(
            label: refresh,
            value: board.refreshSeconds,
            options: [
              for (final interval in refreshes)
                WorkspaceSelectOption(
                  interval,
                  '${wide ? refresh : localized(language, 'Авто', 'Auto')} · ${refreshLabel(interval)}',
                ),
            ],
            onChanged: _saving
                ? null
                : (value) => _setPreferences(refresh: value),
          ),
        ),
      ],
      ..._actions(language, width),
      if (!fitInMenu)
        CatalogButton(
          label: fit,
          icon: Icons.fit_screen_outlined,
          hint: 'fit-charts',
          iconOnly: true,
          onPressed: fitAction,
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
      MenuAnchor(
        menuChildren: [
          Builder(
            builder: (context) => EscapeTarget(
              kind: EscapeKind.close,
              onEscape: MenuController.maybeOf(context)?.close,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!explicitTiming) ...[
                    SubmenuButton(
                      leadingIcon: const Icon(Icons.schedule_outlined),
                      menuChildren: [
                        for (final interval in periods)
                          MenuItemButton(
                            trailingIcon: interval == board.timeRangeSeconds
                                ? const Icon(Icons.check, size: 18)
                                : null,
                            onPressed: _saving
                                ? null
                                : () => _setPreferences(range: interval),
                            child: Text(_duration(interval, language)),
                          ),
                      ],
                      child: Text(period),
                    ),
                    SubmenuButton(
                      leadingIcon: const Icon(Icons.update_outlined),
                      menuChildren: [
                        for (final interval in refreshes)
                          MenuItemButton(
                            trailingIcon: interval == board.refreshSeconds
                                ? const Icon(Icons.check, size: 18)
                                : null,
                            onPressed: _saving
                                ? null
                                : () => _setPreferences(refresh: interval),
                            child: Text(refreshLabel(interval)),
                          ),
                      ],
                      child: Text(refresh),
                    ),
                  ],
                  if (fitInMenu)
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.fit_screen_outlined),
                      onPressed: fitAction,
                      child: Text(fit),
                    ),
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.zoom_in),
                    onPressed: () => _canvas.currentState?.zoomIn(),
                    child: Text(localized(language, 'Увеличить', 'Zoom in')),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.zoom_out),
                    onPressed: () => _canvas.currentState?.zoomOut(),
                    child: Text(localized(language, 'Уменьшить', 'Zoom out')),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.my_location),
                    onPressed: () => _canvas.currentState?.resetView(),
                    child: Text(
                      localized(language, 'К центру', 'Go to center'),
                    ),
                  ),
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.refresh),
                    onPressed: refreshAction,
                    child: Text(localized(language, 'Обновить', 'Refresh')),
                  ),
                  if (_draft == null && GoRouter.maybeOf(context) != null)
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.delete_outline),
                      onPressed: _saving
                          ? null
                          : () => context.push(
                              '/dashboards/${widget.uuid}/delete',
                            ),
                      child: Text(
                        localized(
                          language,
                          'Удалить панель',
                          'Delete dashboard',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        builder: (_, controller, _) => CatalogButton(
          label: localized(language, 'Действия панели', 'Dashboard actions'),
          icon: Icons.more_horiz,
          iconOnly: true,
          hint: 'dashboard-actions',
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
    ];
  }

  String _duration(int seconds, String language) {
    if (seconds % 86400 == 0) {
      return '${seconds ~/ 86400} ${localized(language, 'д', 'd')}';
    }
    if (seconds % 3600 == 0) {
      return '${seconds ~/ 3600} ${localized(language, 'ч', 'h')}';
    }
    if (seconds % 60 == 0) {
      return '${seconds ~/ 60} ${localized(language, 'мин', 'min')}';
    }
    return '$seconds ${localized(language, 'с', 's')}';
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final board = _visible;
    final fullscreen = _fullscreen.isShowing;
    return PopScope(
      canPop: !fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen.isShowing) _toggleFullscreen();
      },
      child: OverlayPortal(
        controller: _fullscreen,
        overlayLocation: OverlayChildLocation.rootOverlay,
        overlayChildBuilder: (context) => Material(
          color: sceneBackground,
          child: SafeArea(
            bottom: false,
            child: FocusScope(
              autofocus: true,
              child: _workspace(board, language, fullscreen: true),
            ),
          ),
        ),
        child: fullscreen
            ? const SizedBox.expand()
            : _workspace(board, language, fullscreen: false),
      ),
    );
  }

  Widget _workspace(
    Dashboard? board,
    String language, {
    required bool fullscreen,
  }) => LayoutBuilder(
    builder: (context, bounds) => WorkspacePage(
      title: board?.name ?? localized(language, 'Панель', 'Dashboard'),
      maxWidth: double.infinity,
      scrollable: false,
      selectable: false,
      dense: true,
      onBack: fullscreen ? _toggleFullscreen : _back,
      actions: board == null
          ? const []
          : _toolbar(board, language, bounds.maxWidth, fullscreen: fullscreen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          if (_failure case final failure?)
            CatalogError(
              language: language,
              error: failure,
              retry: board == null ? _load : null,
            ),
          if (_dataFailure case final failure?)
            CatalogError(language: language, error: failure, retry: _readData),
          if (_loading || _saving) const LinearProgressIndicator(minHeight: 2),
          if (board != null)
            Expanded(
              child: DashboardCanvas(
                key: _canvas,
                tiles: board.tiles,
                language: language,
                editing: _draft != null && !_saving,
                tileBuilder: (tile) => _chart(tile, language),
                onPlacement: _place,
                onEdit: _tileEditor,
                onAdd: _saving ? null : _tileEditor,
              ),
            ),
        ],
      ),
    ),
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
    final label = localized(language, 'Удалить панель', 'Delete dashboard');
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
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 14,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localized(
                language,
                'Будут удалены панель, её визуализации и их связи с узлами.',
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
