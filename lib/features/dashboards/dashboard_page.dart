import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/pepeunit_api.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_shortcut.dart';
import '../../dashboards/dashboard_transfer.dart';
import '../../desktop/desktop_channel.dart';
import '../../desktop/shortcut.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../file_drop.dart';
import '../workspace/app_shell.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'dashboard_canvas.dart';
import 'dashboard_control_editor.dart';
import 'dashboard_control_tile.dart';
import 'dashboard_link.dart';
import 'dashboard_note.dart';
import 'dashboard_tile_editor.dart';
import 'dashboard_transfer_dialogs.dart';
import 'dashboards_chrome.dart';
import 'panel_visualization.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({required this.uuid, this.tileUuid, super.key});

  final String uuid;
  final String? tileUuid;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with WidgetsBindingObserver {
  final _canvas = GlobalKey<DashboardCanvasState>();
  final _schemas = <String, DashboardSourceSchema>{};
  final _schemaRequests = <String, Future<DashboardSourceSchema?>>{};
  final _chartContents =
      <String, ({Object inputs, DashboardTileContent content})>{};
  final _preparedSeries =
      Expando<
        ({DashboardSourceSchema schema, String? path, DashboardSeries series})
      >();
  final _shortcutDrafts = <String, Map<DashboardShortcutTarget, String>>{};
  Dashboard? _dashboard;
  Dashboard? _draft;
  Map<String, DashboardPanel> _seriesTiles = const {};
  Map<String, List<DashboardSeries>> _series = const {};
  int? _seriesRange;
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
  bool _transferring = false;
  bool _dropHot = false;
  bool _reading = false;
  late bool _appVisible;
  bool _standaloneFullscreen = false;
  String? _focusedRouteTile;

  Dashboard? get _visible => _draft ?? _dashboard;
  bool get _busy => _loading || _saving || _transferring;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    _appVisible = _isAppVisible(binding.lifecycleState);
    binding.addObserver(this);
  }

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
    if (oldWidget.tileUuid != widget.tileUuid) {
      _focusedRouteTile = null;
      _focusRequestedTile();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = _isAppVisible(state);
    if (_appVisible == visible) return;
    _appVisible = visible;
    if (_scheduleRefresh()) _refreshCurrentPage();
  }

  bool _isAppVisible(AppLifecycleState? state) => switch (state) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
    _ => true,
  };

  void _reset() {
    _timer?.cancel();
    _generation++;
    _boardRequest++;
    _dataRequest++;
    _dashboard = null;
    _draft = null;
    _seriesTiles = const {};
    _series = const {};
    _seriesRange = null;
    _schemas.clear();
    _schemaRequests.clear();
    _chartContents.clear();
    _shortcutDrafts.clear();
    _failure = null;
    _dataFailure = null;
    _from = null;
    _to = null;
    _loading = true;
    _reading = false;
    _saving = false;
    _transferring = false;
    _dropHot = false;
    _standaloneFullscreen = false;
    _focusedRouteTile = null;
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
      final ids = dashboard.tiles.map((tile) => tile.uuid).toSet();
      _chartContents.removeWhere((uuid, _) => !ids.contains(uuid));
    });
    final uuids = {
      for (final tile in dashboard.tiles)
        if (tile.pendingBindings.isEmpty)
          for (final source in tile.sources) source.unitIoUuid,
    };
    _inspectBoard(uuids);
    _scheduleRefresh();
    _readData(replace: true);
    _focusRequestedTile();
  }

  void _focusRequestedTile() {
    final uuid = widget.tileUuid;
    if (uuid == null || _focusedRouteTile == uuid || _visible == null) return;
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          generation == _generation &&
          widget.tileUuid == uuid &&
          _canvas.currentState?.focusTile(uuid) == true) {
        _focusedRouteTile = uuid;
      }
    });
  }

  bool _scheduleRefresh() {
    _timer?.cancel();
    _timer = null;
    final dashboard = _visible;
    if (!_appVisible ||
        dashboard == null ||
        dashboard.refreshSeconds <= 0 ||
        !dashboard.tiles.any(_readsData)) {
      return false;
    }
    _timer = Timer.periodic(
      Duration(seconds: dashboard.refreshSeconds),
      (_) => _refreshCurrentPage(),
    );
    return true;
  }

  void _refreshCurrentPage() {
    if (mounted && _appVisible && (ModalRoute.isCurrentOf(context) ?? true)) {
      _readData(quiet: true);
    }
  }

  void _refreshManually() {
    if (_busy || _reading) return;
    if (_draft == null) {
      _load();
    } else {
      _readData();
    }
  }

  Future<void> _inspectBoard(Set<String> uuids) async {
    final generation = _generation;
    final pending = uuids.where((uuid) => !_schemas.containsKey(uuid)).toList();
    var updated = false;
    for (var start = 0; start < pending.length; start += 4) {
      if (!mounted || generation != _generation) return;
      final schemas = await Future.wait(
        pending
            .skip(start)
            .take(4)
            .map((uuid) => _inspect(uuid, redraw: false)),
      );
      updated = updated || schemas.any((schema) => schema != null);
    }
    if (updated && mounted && generation == _generation) setState(() {});
  }

  Future<DashboardSourceSchema?> _inspect(
    String uuid, {
    bool redraw = true,
  }) async {
    final cached = _schemas[uuid];
    if (cached != null) return cached;
    final generation = _generation;
    final schema = await _schemaRequests.putIfAbsent(uuid, () async {
      final model = AppScope.of(context);
      try {
        final schema = await model.inspectDashboardSource(uuid);
        if (!mounted || generation != _generation) return null;
        _schemas[uuid] = schema;
        for (final tile in _visible?.tiles ?? const <DashboardPanel>[]) {
          if (tile.sources.any((source) => source.unitIoUuid == uuid)) {
            _chartContents.remove(tile.uuid);
          }
        }
        return schema;
      } catch (_) {
        return null;
      } finally {
        if (generation == _generation) _schemaRequests.remove(uuid);
      }
    });
    if (schema != null && redraw && mounted && generation == _generation) {
      setState(() {});
    }
    return schema;
  }

  Future<void> _readData({bool replace = false, bool quiet = false}) async {
    final dashboard = _visible;
    if (dashboard == null || (!replace && _reading)) return;
    final preview = _draft != null;
    final request = ++_dataRequest;
    final charts = dashboard.tiles.where(_readsData).toList();
    if (charts.isEmpty) {
      setState(() {
        _reading = false;
        _dataFailure = null;
        _seriesTiles = const {};
        _series = const {};
        _seriesRange = null;
      });
      return;
    }
    final to = DateTime.now().toUtc();
    final from = to.subtract(Duration(seconds: dashboard.timeRangeSeconds));
    final previous = _series;
    _reading = true;
    if (!quiet ||
        _seriesRange != dashboard.timeRangeSeconds ||
        _dataFailure != null) {
      setState(() => _dataFailure = null);
    }
    try {
      final model = AppScope.of(context);
      final data = await (preview
          ? model.previewDashboardData(
              dashboard.uuid,
              tiles: charts,
              timeRangeSeconds: dashboard.timeRangeSeconds,
              from: from,
              to: to,
              previous: previous,
            )
          : model.dashboardData(
              dashboard.uuid,
              from: from,
              to: to,
              previous: previous,
            ));
      if (!mounted || request != _dataRequest) return;
      final rangeChanged = _seriesRange != dashboard.timeRangeSeconds;
      final windowChanged = _from != from || _to != to;
      if (quiet &&
          identical(data, previous) &&
          !rangeChanged &&
          _seriesTiles.length == charts.length &&
          charts.every((tile) {
            final prior = _seriesTiles[tile.uuid];
            return prior != null &&
                _sameTileData(tile, prior) &&
                !(windowChanged && _usesTimeBounds(tile, data[tile.uuid]));
          })) {
        _from = from;
        _to = to;
        _reading = false;
        return;
      }
      setState(() {
        final nextTiles = {for (final tile in charts) tile.uuid: tile};
        _chartContents.removeWhere((uuid, _) {
          if (!_seriesTiles.containsKey(uuid)) return false;
          final old = _seriesTiles[uuid]!;
          final tile = nextTiles[uuid];
          return tile == null ||
              rangeChanged ||
              !_sameTileData(tile, old) ||
              !identical(previous[uuid], data[uuid]) ||
              windowChanged && _usesTimeBounds(tile, data[uuid]);
        });
        _seriesTiles = nextTiles;
        _seriesRange = dashboard.timeRangeSeconds;
        _series = data;
        _from = from;
        _to = to;
        _reading = false;
      });
    } catch (error) {
      if (mounted && request == _dataRequest) {
        setState(() {
          _dataFailure = '$error';
          _reading = false;
        });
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
      final model = AppScope.of(context);
      final shortcuts = Map.of(_shortcutDrafts);
      final scope = model.controlScope;
      if (scope != null) {
        for (final entry in shortcuts.entries) {
          model.checkDashboardShortcuts(
            scope,
            dashboard.uuid,
            entry.key,
            entry.value,
          );
        }
      }
      final saved = await model.saveDashboard(dashboard);
      if (!mounted || generation != _generation) return;
      _show(saved);
      if (scope != null) {
        for (final entry in shortcuts.entries) {
          await model.setDashboardShortcuts(
            scope,
            saved.uuid,
            entry.key,
            entry.value,
          );
          if (!mounted || generation != _generation) return;
          _shortcutDrafts.remove(entry.key);
        }
      }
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
    if (_saving || _transferring) return;
    if (_draft != null) {
      setState(() {
        _draft = null;
        _failure = null;
        _shortcutDrafts.clear();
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

  Future<void> _tileEditor([
    DashboardPanel? existing,
    String kind = 'chart',
  ]) async {
    final board = _visible;
    final type = existing?.type ?? kind;
    if (board == null || _busy || (existing == null && !board.canAddPanel)) {
      return;
    }
    if (existing != null && existing.pendingBindings.isNotEmpty) {
      await _bindPanel(existing);
      return;
    }
    final generation = _generation;
    final model = AppScope.of(context);
    final position = existing == null
        ? nextDashboardTile(
            board.tiles,
            viewportAspectRatio: _canvas.currentState?.aspectRatio,
          )
        : existing.geometry;
    Map<DashboardShortcutTarget, String>? hotkeys;
    final result = await showDialog<DashboardTileEdit>(
      context: context,
      builder: (context) => switch (type) {
        'controls' => DashboardControlEditor(
          model: model,
          language: model.vault.language,
          position: position,
          panel: existing,
          dashboardUuid: isNativeDesktop ? board.uuid : null,
          shortcuts: _shortcutDrafts[existing?.uuid],
          checkShortcuts: (keys) {
            final id = existing?.uuid ?? keys.keys.firstOrNull?.tileUuid;
            final scope = model.controlScope;
            if (id == null || scope == null) return;
            model.checkDashboardShortcuts(scope, board.uuid, id, keys);
            final chords = {
              for (final entry in _shortcutDrafts.entries)
                if (entry.key != id)
                  ...entry.value.values.map(normalizeShortcut),
            };
            if (keys.values.map(normalizeShortcut).any(chords.contains)) {
              throw const LocalFailure(
                'Горячая клавиша уже назначена другой плитке.',
                'The shortcut is already assigned to another tile.',
              );
            }
          },
          onShortcuts: (keys) => hotkeys = keys,
        ),
        'link' => DashboardLinkEditor(
          language: model.vault.language,
          position: position,
          panel: existing,
          tiles: board.tiles,
        ),
        'note' => DashboardNoteEditor(
          language: model.vault.language,
          position: position,
          panel: existing,
        ),
        _ => DashboardTileEditor(
          model: model,
          language: model.vault.language,
          panel: existing,
          position: position,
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
              final from = to.subtract(
                Duration(seconds: board.timeRangeSeconds),
              );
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
      },
    );
    if (!mounted || generation != _generation || result == null) return;
    final current = _visible;
    if (current == null) return;
    final tile = result.tile;
    if (isNativeDesktop && result.remove && existing?.control != null) {
      _shortcutDrafts[existing!.uuid] = const {};
    } else if (tile != null && hotkeys != null) {
      _shortcutDrafts[tile.uuid] = hotkeys!;
    }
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
      setState(() {
        _draft = changed;
        if (result.remove) _chartContents.remove(existing?.uuid);
      });
      _scheduleRefresh();
      _readData(replace: true);
    }
  }

  void _place(String uuid, DashboardTileGeometry position) {
    final draft = _draft;
    if (draft == null || _busy) return;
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
    if (tile.pendingBindings.isNotEmpty) {
      return DashboardTileContent(
        DashboardPendingTile(
          panel: tile,
          language: language,
          onPressed: _busy ? null : () => _bindPanel(tile),
        ),
      );
    }
    if (tile.type == 'note') {
      return DashboardTileContent(DashboardNoteTile(text: tile.note ?? ''));
    }
    final isAction = tile.control != null || tile.link != null;
    final prior = _seriesTiles[tile.uuid];
    final matching =
        !isAction &&
        _seriesRange == _visible?.timeRangeSeconds &&
        prior != null &&
        _sameTileData(tile, prior);
    final loading = !isAction && _reading && !matching;
    final enabled = isAction && _draft == null && !_busy;
    final data = matching
        ? _series[tile.uuid] ?? const <DashboardSeries>[]
        : const <DashboardSeries>[];
    final hasTimeBounds = matching && _usesTimeBounds(tile, data);
    final start = hasTimeBounds ? _from : null;
    final end = hasTimeBounds ? _to : null;
    final inputs = (tile, language, loading, enabled, data, start, end);
    final cached = _chartContents[tile.uuid];
    if (cached != null && cached.inputs == inputs) return cached.content;
    final content = _buildChart(
      tile,
      language,
      data,
      start,
      end,
      loading,
      enabled,
    );
    _chartContents[tile.uuid] = (inputs: inputs, content: content);
    return content;
  }

  Future<void> _bindPanel(DashboardPanel tile) async {
    final board = _visible;
    if (board == null || _busy) return;
    final generation = _generation;
    final model = AppScope.of(context);
    final editing = _draft != null;
    await _runTransfer(() async {
      final result = await bindDashboardPanel(
        context,
        panel: tile,
        model: model,
        language: model.vault.language,
        editing: editing,
      );
      if (result == null || !mounted || generation != _generation) return;
      final changed = board.copyWith(
        tiles: [
          for (final panel in board.tiles)
            if (panel.uuid != tile.uuid)
              panel
            else if (!result.remove)
              result.tile!,
        ],
      );
      if (editing) {
        if (result.remove) _shortcutDrafts[tile.uuid] = {};
        setState(() => _draft = changed);
        _scheduleRefresh();
        _readData(replace: true);
      } else {
        await _save(changed);
      }
    });
  }

  Future<void> _runTransfer(Future<void> Function() action) async {
    if (_busy) return;
    final generation = _generation;
    setState(() {
      _transferring = true;
      _dropHot = false;
      _failure = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _failure = '$error');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _transferring = false);
      }
    }
  }

  Future<void> _exportDashboard({bool selectPanels = false}) async {
    final board = _dashboard;
    if (board == null || _busy) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final session = DashboardTransferSession(model);
    await _runTransfer(() async {
      final panels = selectPanels
          ? await selectDashboardPanels(context, board, language)
          : null;
      if (!mounted || (selectPanels && panels == null)) return;
      await session.export(board, language, panels: panels);
    });
  }

  Future<void> _importDashboard({DropItemFile? droppedFile}) async {
    final original = _visible;
    if (original == null || _busy) return;
    final generation = _generation;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final session = DashboardTransferSession(model);
    await _runTransfer(() async {
      final DashboardTransfer? file;
      if (droppedFile == null) {
        file = await pickDashboardTransfer(model, language);
      } else {
        if (await droppedFile.length() > DashboardTransfer.maxFileBytes) {
          throw const LocalFailure(
            'JSON-файл слишком большой.',
            'The JSON file is too large.',
          );
        }
        file = DashboardTransfer.decode(await droppedFile.readAsBytes());
      }
      if (file == null || !mounted || generation != _generation) return;
      session.check();
      if (file.kind == DashboardTransferKind.dashboard) {
        if (droppedFile != null) throw wrongPanelFile;
        final imported = await importDashboardDialog(
          context,
          session: session,
          file: file,
          language: language,
          currentName: original.name,
        );
        final router = mounted ? GoRouter.maybeOf(context) : null;
        if (imported != null &&
            router != null &&
            generation == _generation &&
            session.current) {
          unawaited(router.push<void>('/dashboards/${imported.uuid}'));
        }
        return;
      }
      final added = await session.resolve(file);
      if (!mounted || generation != _generation) return;
      final changed = original.copyWith(
        tiles: appendDashboardPanels(original.tiles, added),
      );
      if (_draft != null) {
        setState(() => _draft = changed);
        _scheduleRefresh();
        _readData(replace: true);
      } else {
        await _save(changed);
      }
    });
  }

  DashboardTileContent _buildChart(
    DashboardPanel tile,
    String language,
    List<DashboardSeries> data,
    DateTime? start,
    DateTime? end,
    bool loading,
    bool enabled,
  ) {
    if (tile.control case final control?) {
      return DashboardTileContent(
        DashboardControlTile(
          model: AppScope.of(context),
          language: language,
          control: control,
          tileUuid: tile.uuid,
          dashboardUuid: widget.uuid,
          enabled: enabled,
        ),
      );
    }
    if (tile.link case final link?) {
      return DashboardTileContent(
        DashboardLinkTile(
          link: link,
          language: language,
          open: enabled ? (uri) => _openLink(uri, language) : null,
        ),
      );
    }
    if (loading) {
      return const DashboardTileContent(
        Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final visualization = _visualization(
      tile,
      language,
      data,
      start: start,
      end: end,
      showNotice: false,
    );
    return DashboardTileContent(
      visualization,
      notice: visualization.buildNotice(context),
    );
  }

  Future<void> _openLink(Uri uri, String language) async {
    if (uri.hasScheme) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } catch (_) {
        // The launcher can report an unavailable application by throwing.
      }
    } else {
      final current = '/dashboards/${Uri.encodeComponent(widget.uuid)}';
      final tile = uri.path.isEmpty
          ? dashboardFragmentTile(uri)
          : uri.path == current
          ? uri.queryParameters['tile']
          : null;
      if (tile != null) {
        if (_canvas.currentState?.focusTile(tile) == true) return;
      } else if (uri.path.isNotEmpty) {
        final router = GoRouter.maybeOf(context);
        if (router != null) {
          if (_fullscreen) _toggleFullscreen();
          router.push<void>(uri.toString());
          return;
        }
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          localized(
            language,
            'Не удалось открыть ссылку.',
            'Could not open the link.',
          ),
        ),
      ),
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
    final bySource = {for (final series in data) series.unitIoUuid: series};
    final series = [
      for (final source in tile.sources)
        if (bySource[source.unitIoUuid] case final item?)
          _prepareSeries(item, source.fieldPath),
    ];
    return PanelVisualization(
      key: ValueKey(tile.uuid),
      type: tile.type,
      imageFormat: tile.imageFormat,
      statistic: tile.statistic,
      showTime: tile.showTime,
      showSource: tile.showSource,
      showNotice: showNotice,
      colors: tile.colors,
      paletteOffset: dashboardPaletteOffset(tile.uuid),
      series: series,
      language: language,
      unit: tile.unit,
      valueFormat: tile.valueFormat,
      xTransform: tile.xTransform,
      yTransform: tile.yTransform,
      minimum: tile.min,
      maximum: tile.max,
      start: start,
      end: end,
    );
  }

  DashboardSeries _prepareSeries(DashboardSeries source, String? path) {
    final schema = _schemas[source.unitIoUuid];
    if (schema == null) return source;
    final cached = _preparedSeries[source];
    if (cached != null &&
        identical(cached.schema, schema) &&
        cached.path == path) {
      return cached.series;
    }
    final series = source.withSchema(schema, fieldPath: path);
    _preparedSeries[source] = (schema: schema, path: path, series: series);
    return series;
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
    final compact =
        width < (language == 'ru' ? 870 : 800) ||
        (width >= 940 && width < 1060);
    final canAdd = !_busy && board.canAddPanel;
    return [
      if (draft != null) ...[
        CatalogButton(
          label: localized(language, 'Отмена', 'Cancel'),
          icon: Icons.close,
          hint: 'button-close',
          iconOnly: compact,
          danger: true,
          onPressed: _busy ? null : _back,
        ),
        CatalogButton(
          label: localized(language, 'Готово', 'Done'),
          icon: Icons.check,
          hint: 'save-layout',
          iconOnly: compact,
          primary: true,
          busy: _saving,
          onPressed: _busy ? null : () => _save(draft),
        ),
      ] else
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
      _addMenu(language, canAdd: canAdd, compact: compact),
      if (draft == null) _dashboardSettings(language),
    ];
  }

  Widget _addMenu(
    String language, {
    required bool canAdd,
    required bool compact,
  }) => DashboardMenu(
    alignment: AlignmentDirectional.bottomEnd,
    items: _addItems(language, canAdd: canAdd),
    builder: (_, controller, _) => CatalogButton(
      label: localized(language, 'Добавить', 'Add'),
      icon: Icons.add,
      hint: 'add-tile',
      iconOnly: compact,
      primary: _draft == null,
      onPressed: canAdd
          ? () => controller.isOpen ? controller.close() : controller.open()
          : null,
    ),
  );

  List<Widget> _addItems(String language, {required bool canAdd}) => [
    for (final (type, ru, en, icon) in [
      ('chart', 'График', 'Chart', Icons.show_chart),
      ('controls', 'Управление', 'Controls', Icons.gamepad_outlined),
      ('link', 'Ссылка', 'Link', Icons.link),
      ('note', 'Текстовый блок', 'Text block', Icons.notes),
    ])
      MenuItemButton(
        leadingIcon: Icon(icon),
        onPressed: canAdd ? () => _tileEditor(null, type) : null,
        child: Text(localized(language, ru, en)),
      ),
  ];

  Widget _mobileActions(Dashboard board, String language) {
    final draft = _draft;
    return _dashboardSettings(
      language,
      layoutActions: [
        if (draft == null)
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_outlined),
            onPressed: _busy ? null : () => setState(() => _draft = board),
            child: Text(localized(language, 'Изменить', 'Edit')),
          )
        else ...[
          MenuItemButton(
            leadingIcon: const Icon(Icons.check),
            onPressed: _busy ? null : () => _save(draft),
            child: Text(localized(language, 'Готово', 'Done')),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.close),
            onPressed: _busy ? null : _back,
            child: Text(localized(language, 'Отмена', 'Cancel')),
          ),
        ],
        ..._addItems(language, canAdd: !_busy && board.canAddPanel),
      ],
    );
  }

  Widget _dashboardSettings(
    String language, {
    List<Widget> layoutActions = const [],
  }) => DashboardMenu(
    alignment: AlignmentDirectional.bottomEnd,
    items: [
      ...layoutActions,
      if (_draft == null) ...[
        MenuItemButton(
          leadingIcon: const Icon(Icons.file_upload_outlined),
          onPressed: _busy ? null : () => _importDashboard(),
          child: Text(localized(language, 'Импорт', 'Import')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.file_download_outlined),
          onPressed: _busy ? null : () => _exportDashboard(),
          child: Text(localized(language, 'Экспорт', 'Export')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.dashboard_customize_outlined),
          onPressed: _busy || _dashboard?.tiles.isNotEmpty != true
              ? null
              : () => _exportDashboard(selectPanels: true),
          child: Text(localized(language, 'Экспорт плиток', 'Export panels')),
        ),
        if (GoRouter.maybeOf(context) != null)
          MenuItemButton(
            style: dashboardMenuItemStyle(danger: true),
            leadingIcon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : _openDelete,
            child: Text(
              localized(language, 'Удалить дашборд', 'Delete dashboard'),
            ),
          ),
      ],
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
        return FileDrop(
          enable: !_busy && (ModalRoute.isCurrentOf(context) ?? true),
          hot: _dropHot,
          onHot: (hot) => setState(() => _dropHot = hot),
          onDrop: (details) {
            if (_busy) return;
            final file = details.files.singleOrNull;
            if (file is! DropItemFile ||
                !file.name.toLowerCase().endsWith('.json')) {
              setState(() {
                _dropHot = false;
                _failure = wrongPanelFile.toString();
              });
              return;
            }
            _importDashboard(droppedFile: file);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              DashboardCanvas(
                key: _canvas,
                tiles: board.tiles,
                language: language,
                editing: _draft != null && !_busy,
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
              if (_dropHot)
                IgnorePointer(
                  child: Center(
                    child: WorkspaceSurface(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        localized(
                          language,
                          'Перетащите JSON с плитками сюда',
                          'Drop the panels JSON file here',
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
      final mobile = width < 560;
      final titleSize = mobile ? 22.0 : 32.0;
      final compactHeader =
          mobile &&
          width >= 320 &&
          MediaQuery.textScalerOf(context).scale(titleSize) <= titleSize * 1.5;
      final inlineTiming = width >= 940 || compactHeader;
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
              onRefresh: _busy ? null : _refreshManually,
              tight: mobile,
              iconOnlyRefresh: mobile,
              inlineCompact: compactHeader,
            );
      return WorkspacePage(
        title: board?.name ?? localized(language, 'Панель', 'Dashboard'),
        titleStyle: TextStyle(fontSize: titleSize),
        matchBottomInset: true,
        maxWidth: double.infinity,
        scrollable: false,
        selectable: false,
        dense: true,
        onBack: fullscreen ? _toggleFullscreen : _back,
        actions: [
          if (inlineTiming) ?timing,
          if (board != null)
            if (mobile)
              _mobileActions(board, language)
            else
              ..._actions(board, language, width),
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
            if (AppScope.of(context).backgroundControlError case final error?)
              CatalogError(language: language, error: error),
            if (_loading ||
                _saving ||
                (_transferring && (ModalRoute.isCurrentOf(context) ?? true)))
              const LinearProgressIndicator(minHeight: 2),
            if (board != null)
              Expanded(child: _dashboardCanvas(board, language, fullscreen)),
          ],
        ),
      );
    },
  );
}

bool _readsData(DashboardPanel tile) =>
    tile.pendingBindings.isEmpty && tile.sources.isNotEmpty;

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

bool _usesTimeBounds(DashboardPanel tile, List<DashboardSeries>? data) {
  if (data == null || !data.any((series) => series.points.isNotEmpty)) {
    return false;
  }
  return switch (tile.type) {
    'stat' ||
    'text' ||
    'table' ||
    'logs' ||
    'image' ||
    'gauge' ||
    'bargauge' ||
    'piechart' ||
    'xychart' ||
    'histogram' ||
    'trend' => false,
    _ => true,
  };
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
