import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../units/pipe.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

const _topicPageSize = 24;
const _searchDelay = Duration(milliseconds: 220);

class DashboardSourcePicker extends StatefulWidget {
  const DashboardSourcePicker({
    required this.model,
    required this.language,
    required this.selected,
    required this.onToggle,
    super.key,
  });

  final AppModel model;
  final String language;
  final Set<String> selected;
  final void Function(Unit, UnitIo, String, bool) onToggle;

  @override
  State<DashboardSourcePicker> createState() => _DashboardSourcePickerState();
}

class _DashboardSourcePickerState extends State<DashboardSourcePicker>
    with AutomaticKeepAliveClientMixin<DashboardSourcePicker> {
  final _ios = <String, _UnitPipes>{};
  List<Unit> _units = const [];
  String _query = '';
  String? _expanded;
  String? _error;
  bool _mine = true;
  bool _showFilters = false;
  bool _loading = true;
  int _revision = 0;
  int _offset = 0;
  int _count = 0;
  Timer? _debounce;

  int get _deviceLimit => widget.model.cappedLimit(catalogPageSize);
  int get _topicLimit => widget.model.cappedLimit(_topicPageSize);

  @override
  bool get wantKeepAlive => true;

  String _t(String ru, String en) => localized(widget.language, ru, en);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadUnits();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final page in _ios.values) {
      page.debounce?.cancel();
    }
    super.dispose();
  }

  void _search({String? query, bool? mine}) {
    _debounce?.cancel();
    setState(() {
      _revision++;
      _query = query ?? _query;
      _mine = mine ?? _mine;
      _units = const [];
      _expanded = null;
      _error = null;
      _loading = true;
      _offset = 0;
      _count = 0;
    });
    if (query != null) {
      _debounce = Timer(_searchDelay, _loadUnits);
    } else {
      _loadUnits();
    }
  }

  Future<void> _loadUnits([int? nextOffset]) async {
    final request = ++_revision;
    final offset = nextOffset ?? _offset;
    final limit = _deviceLimit;
    final model = widget.model;
    final search = _query.trim();
    setState(() {
      if (offset != _offset) {
        _units = const [];
        _expanded = null;
      }
      _offset = offset;
      _loading = true;
      _error = null;
    });
    try {
      final page = _mine
          ? await model.listUnits(
              offset: offset,
              limit: limit,
              query: UnitQuery()..text = search,
            )
          : await model.listDashboardSharedUnits(
              offset: offset,
              limit: limit,
              search: search,
            );
      if (!mounted || request != _revision) return;
      final lastOffset = _lastOffset(page.count, limit);
      if (offset > lastOffset) {
        await _loadUnits(lastOffset);
        return;
      }
      setState(() {
        _count = page.count;
        _units = page.units;
      });
    } catch (error) {
      if (mounted && request == _revision) setState(() => _error = '$error');
    } finally {
      if (mounted && request == _revision) setState(() => _loading = false);
    }
  }

  void _stepDevices(int direction) {
    if (_loading) return;
    final limit = _deviceLimit;
    final next = pageShift(
      direction: direction,
      offset: _offset,
      limit: limit,
      count: _count,
      capacity: limit,
    );
    if (next != null) _loadUnits(next);
  }

  void _open(Unit unit) {
    final page = _ios.putIfAbsent(unit.uuid, _UnitPipes.new);
    setState(() => _expanded = _expanded == unit.uuid ? null : unit.uuid);
    if (_expanded == unit.uuid &&
        !page.loaded &&
        !page.loading &&
        page.error == null) {
      _loadIos(unit.uuid, page);
    }
  }

  void _searchIos(String uuid, _UnitPipes page, String query) {
    page.debounce?.cancel();
    setState(() {
      page.revision++;
      page.query = query;
      page.choices = const [];
      page.offset = 0;
      page.count = 0;
      page.loaded = false;
      page.loading = true;
      page.error = null;
    });
    page.debounce = Timer(_searchDelay, () => _loadIos(uuid, page));
  }

  Future<void> _loadIos(String uuid, _UnitPipes page, [int? nextOffset]) async {
    final request = ++page.revision;
    final offset = nextOffset ?? page.offset;
    final limit = _topicLimit;
    setState(() {
      if (offset != page.offset) {
        page.choices = const [];
        page.loaded = false;
      }
      page.offset = offset;
      page.loading = true;
      page.error = null;
    });
    try {
      final result = await widget.model.listDashboardIos(
        uuid,
        offset: offset,
        limit: limit,
        search: page.query.trim(),
      );
      if (!mounted || request != page.revision) return;
      final lastOffset = _lastOffset(result.count, limit);
      if (offset > lastOffset) {
        await _loadIos(uuid, page, lastOffset);
        return;
      }
      final choices = <_PipeChoice>[];
      for (final io in result.ios) {
        final policy = pipePolicySettingsOfStored(io.pipeYml);
        if (io.pipeActive && policy != null) {
          choices.add((io: io, policy: policy));
        }
      }
      setState(() {
        page.loaded = true;
        page.count = result.count;
        page.choices = choices;
      });
    } catch (error) {
      if (mounted && request == page.revision) {
        setState(() => page.error = '$error');
      }
    } finally {
      if (mounted && request == page.revision) {
        setState(() => page.loading = false);
      }
    }
  }

  void _stepTopics(String uuid, _UnitPipes page, int direction) {
    if (page.loading) return;
    final limit = _topicLimit;
    final next = pageShift(
      direction: direction,
      offset: page.offset,
      limit: limit,
      count: page.count,
      capacity: limit,
    );
    if (next != null) _loadIos(uuid, page, next);
  }

  int _lastOffset(int count, int limit) =>
      count == 0 ? 0 : (count - 1) ~/ limit * limit;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        _deviceToolbar(),
        if (_showFilters)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
            child: CatalogFilterGroup(
              label: _t('Владелец', 'Owner'),
              choices: [
                (
                  label: _t('Мои устройства', 'My devices'),
                  selected: _mine,
                  onTap: () {
                    if (!_mine) _search(mine: true);
                  },
                ),
                (
                  label: _t('Другие устройства', 'Other devices'),
                  selected: !_mine,
                  onTap: () {
                    if (_mine) _search(mine: false);
                  },
                ),
              ],
            ),
          ),
        if (_error case final error?)
          CatalogError(
            language: widget.language,
            error: error,
            retry: _loadUnits,
          ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_count > _deviceLimit || _offset > 0)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: CatalogPagination(
              key: const ValueKey('dashboard-device-pages'),
              language: widget.language,
              offset: _offset,
              limit: _deviceLimit,
              count: _count,
              busy: _loading,
              onStep: _stepDevices,
            ),
          ),
        if (_units.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, unit) in _units.indexed) ...[
                if (index > 0)
                  Divider(
                    color: workspaceBorder.withValues(alpha: .55),
                    height: 1,
                    indent: 6,
                    endIndent: 6,
                  ),
                _device(unit),
              ],
            ],
          )
        else if (!_loading && _error == null)
          _hint(_t('Устройства не найдены.', 'No devices found.')),
      ],
    );
  }

  Widget _deviceToolbar() => LayoutBuilder(
    builder: (context, bounds) => Row(
      spacing: 8,
      children: [
        Expanded(
          child: CatalogSearchField(
            key: const ValueKey('dashboard-device-search'),
            label: _t('Найти устройство по имени', 'Find a device by name'),
            value: _query,
            onChanged: (value) => _search(query: value),
          ),
        ),
        CatalogButton(
          label: _t('Фильтры', 'Filters'),
          icon: Icons.tune,
          hint: 'catalog-filters',
          iconOnly: bounds.maxWidth < 375,
          selected: _showFilters,
          onPressed: () => setState(() => _showFilters = !_showFilters),
        ),
      ],
    ),
  );

  Widget _device(Unit unit) {
    final expanded = _expanded == unit.uuid;
    final page = _ios[unit.uuid];
    return Column(
      key: ValueKey('dashboard-device:${unit.uuid}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expanded,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            onTap: () => _open(unit),
            leading: const Icon(Icons.devices_other, size: 20),
            title: Tooltip(
              message: unit.name,
              excludeFromSemantics: true,
              child: Text(
                unit.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17),
              ),
            ),
            trailing: Icon(
              expanded ? Icons.expand_less : Icons.expand_more,
              size: 20,
            ),
          ),
        ),
        if (expanded && page != null)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
            child: _topics(unit, page),
          ),
      ],
    );
  }

  Widget _topics(Unit unit, _UnitPipes page) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      CatalogSearchField(
        key: ValueKey('dashboard-topic-search:${unit.uuid}'),
        label: _t('Найти топик', 'Find a topic'),
        value: page.query,
        onChanged: (query) => _searchIos(unit.uuid, page, query),
      ),
      if (page.count > _topicLimit || page.offset > 0)
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: CatalogPagination(
            key: ValueKey('dashboard-topic-pages:${unit.uuid}'),
            language: widget.language,
            offset: page.offset,
            limit: _topicLimit,
            count: page.count,
            busy: page.loading,
            onStep: (direction) => _stepTopics(unit.uuid, page, direction),
          ),
        ),
      if (page.error case final error?)
        CatalogError(
          language: widget.language,
          error: error,
          retry: () => _loadIos(unit.uuid, page),
        ),
      if (page.loading) const LinearProgressIndicator(minHeight: 2),
      if (page.choices.isNotEmpty)
        _topicGrid(unit, page.choices)
      else if (page.loaded)
        _hint(
          page.query.trim().isEmpty
              ? _t(
                  'Нет доступных I/O с настроенным DataPipe.',
                  'No accessible I/O with configured DataPipe.',
                )
              : _t('Топики не найдены.', 'No matching topics.'),
        ),
    ],
  );

  Widget _topicGrid(Unit unit, List<_PipeChoice> choices) => Material(
    type: MaterialType.transparency,
    child: LayoutBuilder(
      builder: (context, bounds) {
        const gap = 6.0;
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final preferredWidth = 200.0 * textScale.clamp(1, 2);
        final columns = ((bounds.maxWidth + gap) / (preferredWidth + gap))
            .floor()
            .clamp(1, 3);
        final width = (bounds.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: 2,
          children: [
            for (final choice in choices)
              SizedBox(width: width, child: _io(unit, choice)),
          ],
        );
      },
    ),
  );

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Text(text, style: const TextStyle(color: workspaceSecondary)),
  );

  Widget _io(Unit unit, _PipeChoice choice) {
    final io = choice.io;
    final type = choice.policy['policy_type'] as String;
    final count = choice.policy['n_records_count'];
    final seconds = choice.policy['time_window_size'];
    final description = [
      io.input ? _t('Вход', 'Input') : _t('Выход', 'Output'),
      type == 'NRecords' && count is int
          ? _t('До $count записей', 'Up to $count records')
          : pipePolicyLabel(widget.language, type),
      if ((type == 'TimeWindow' || type == 'Aggregation') && seconds is int)
        _window(seconds),
    ].join(' · ');
    final checked = widget.selected.contains(io.uuid);
    return CheckboxListTile(
      key: ValueKey(io.uuid),
      controlAffinity: ListTileControlAffinity.leading,
      dense: true,
      horizontalTitleGap: 4,
      minLeadingWidth: 28,
      minTileHeight: 54,
      minVerticalPadding: 4,
      activeColor: accessColor,
      checkColor: Colors.white,
      hoverColor: accessColor.withValues(alpha: .14),
      tileColor: checked ? accessColor.withValues(alpha: .12) : null,
      title: Tooltip(
        message: io.topic,
        excludeFromSemantics: true,
        child: Text(
          io.topic,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
      ),
      subtitle: Text(
        description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13),
      ),
      value: checked,
      onChanged: (value) => widget.onToggle(unit, io, type, value ?? false),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(4, 0, 8, 0),
    );
  }

  String _window(int seconds) {
    if (seconds % 86400 == 0) return '${seconds ~/ 86400} ${_t('дн.', 'd')}';
    if (seconds % 3600 == 0) return '${seconds ~/ 3600} ${_t('ч', 'h')}';
    if (seconds % 60 == 0) return '${seconds ~/ 60} ${_t('мин', 'min')}';
    return '$seconds ${_t('с', 's')}';
  }
}

typedef _PipeChoice = ({UnitIo io, Map<String, Object?> policy});

class _UnitPipes {
  List<_PipeChoice> choices = const [];
  String query = '';
  int revision = 0;
  int offset = 0;
  int count = 0;
  bool loading = false;
  bool loaded = false;
  String? error;
  Timer? debounce;
}
