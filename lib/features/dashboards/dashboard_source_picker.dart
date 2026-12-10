import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../locale/languages.dart';
import '../../units/pipe.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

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

class _DashboardSourcePickerState extends State<DashboardSourcePicker> {
  final _units = <String, Unit>{};
  final _ios = <String, _UnitPipes>{};
  String _query = '';
  String? _expanded;
  String? _error;
  bool _mine = true;
  bool _loading = true;
  int _revision = 0;
  int _offset = 0;
  int _count = 0;
  Timer? _debounce;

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
    super.dispose();
  }

  void _search({String? query, bool? mine}) {
    _debounce?.cancel();
    setState(() {
      _revision++;
      _query = query ?? _query;
      _mine = mine ?? _mine;
      _units.clear();
      _expanded = null;
      _error = null;
      _loading = true;
      _offset = 0;
      _count = 0;
    });
    if (query != null) {
      _debounce = Timer(const Duration(milliseconds: 220), _loadUnits);
    } else {
      _loadUnits();
    }
  }

  Future<void> _loadUnits() async {
    final request = ++_revision;
    final offset = _offset;
    final model = widget.model;
    final search = _query.trim();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = _mine
          ? await model.listUnits(
              offset: offset,
              limit: catalogPageSize,
              query: UnitQuery()..text = search,
            )
          : await model.listDashboardSharedUnits(
              offset: offset,
              limit: catalogPageSize,
              search: search,
            );
      if (!mounted || request != _revision) return;
      setState(() {
        _count = page.count;
        _offset = page.units.isEmpty ? page.count : offset + page.units.length;
        for (final unit in page.units) {
          _units[unit.uuid] = unit;
        }
      });
    } catch (error) {
      if (mounted && request == _revision) setState(() => _error = '$error');
    } finally {
      if (mounted && request == _revision) setState(() => _loading = false);
    }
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

  Future<void> _loadIos(String uuid, _UnitPipes page) async {
    final offset = page.offset;
    setState(() {
      page.loading = true;
      page.error = null;
    });
    try {
      final result = await widget.model.listDashboardIos(
        uuid,
        offset: offset,
        limit: catalogPageSize,
      );
      if (!mounted) return;
      setState(() {
        page.loaded = true;
        page.count = result.count;
        page.offset = result.ios.isEmpty
            ? result.count
            : offset + result.ios.length;
        for (final io in result.ios) {
          final policy = pipePolicySettingsOfStored(io.pipeYml);
          if (io.pipeActive && policy != null) {
            page.choices[io.uuid] = (io: io, policy: policy);
          }
        }
      });
    } catch (error) {
      if (mounted) setState(() => page.error = '$error');
    } finally {
      if (mounted) setState(() => page.loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          CatalogButton(
            label: _t('Мои устройства', 'My devices'),
            selected: _mine,
            onPressed: _mine ? null : () => _search(mine: true),
          ),
          CatalogButton(
            label: _t('Другие устройства', 'Other devices'),
            selected: !_mine,
            onPressed: _mine ? () => _search(mine: false) : null,
          ),
        ],
      ),
      CatalogSearchField(
        label: _t('Найти устройство по имени', 'Find a device by name'),
        value: _query,
        onChanged: (value) => _search(query: value),
      ),
      if (_error case final error?)
        CatalogError(
          language: widget.language,
          error: error,
          retry: _loadUnits,
        ),
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      if (_units.isNotEmpty)
        WorkspaceSurface(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (MediaQuery.sizeOf(context).height * .4).clamp(
                240,
                430,
              ),
            ),
            child: ListView(
              primary: false,
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [for (final unit in _units.values) _device(unit)],
            ),
          ),
        )
      else if (!_loading && _error == null && _offset >= _count)
        _hint(_t('Устройства не найдены.', 'No devices found.')),
      if (!_loading && _error == null && _offset < _count)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _loadUnits,
            child: Text(_t('Загрузить ещё устройства', 'Load more devices')),
          ),
        ),
    ],
  );

  Widget _device(Unit unit) {
    final expanded = _expanded == unit.uuid;
    final page = _ios[unit.uuid];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expanded,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            onTap: () => _open(unit),
            leading: const Icon(Icons.devices_other, size: 20),
            title: Text(
              unit.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17),
            ),
            trailing: Icon(
              expanded ? Icons.expand_less : Icons.expand_more,
              size: 20,
            ),
          ),
        ),
        if (expanded && page != null) ...[
          if (page.error case final error?)
            CatalogError(
              language: widget.language,
              error: error,
              retry: () => _loadIos(unit.uuid, page),
            ),
          for (final choice in page.choices.values) _io(unit, choice),
          if (page.loading) const LinearProgressIndicator(minHeight: 2),
          if (page.loaded && page.choices.isEmpty && page.offset >= page.count)
            _hint(
              _t(
                'Нет доступных I/O с настроенным DataPipe.',
                'No accessible I/O with configured DataPipe.',
              ),
            ),
          if (!page.loading && page.error == null && page.offset < page.count)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => _loadIos(unit.uuid, page),
                child: Text(_t('Загрузить ещё I/O', 'Load more I/O')),
              ),
            ),
        ],
      ],
    );
  }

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
    return CheckboxListTile(
      key: ValueKey(io.uuid),
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        io.topic,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16),
      ),
      subtitle: Text(
        description,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14),
      ),
      value: widget.selected.contains(io.uuid),
      onChanged: (value) => widget.onToggle(unit, io, type, value ?? false),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 10, 0),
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
  final choices = <String, _PipeChoice>{};
  int offset = 0;
  int count = 0;
  bool loading = false;
  bool loaded = false;
  String? error;
}
