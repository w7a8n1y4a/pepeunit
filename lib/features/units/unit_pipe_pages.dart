import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../navigation/back.dart';
import '../../units/pipe.dart';
import '../../units/unit.dart';
import '../hex_page.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

export 'unit_pipe_editor_page.dart';

/// DataPipe of one node. The whole section wears the DataPipe cell color of
/// the node menu, the node's own direction color stays out of it.
///
/// The flag switches the pipe. Off, every other cell is shown and does
/// nothing. Clearing the stored data opens an explicit confirmation.
class UnitPipePage extends StatefulWidget {
  const UnitPipePage({required this.uuid, super.key});

  final String uuid;

  @override
  State<UnitPipePage> createState() => _UnitPipePageState();
}

class _UnitPipePageState extends State<UnitPipePage> {
  UnitIo? _io;
  String? _failure;
  var _open = false;
  var _loading = true;

  /// Id of the cell whose request is running.
  String? _pending;
  var _confirming = false;

  /// Cell that just finished, for a short «done» on its lower edge.
  String? _done;
  Timer? _doneTimer;

  bool get _ready => _io != null && !_loading;
  bool get _on => _io?.pipeActive == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    // LastValue keeps its one record only in Postgres: there is nothing to
    // upload or download, so those cells are not drawn.
    final lastValue = pipePolicyOfStored(_io?.pipeYml) == 'LastValue';
    final ids = _confirming
        ? const ['confirm']
        : [
            'flag',
            'editor',
            'data',
            if (!lastValue) ...['import', 'export'],
            'clear',
          ];
    final placed = cardBoard(ids, wide: wide);
    final slots = <HexSlot>[for (final slot in placed) _slot(slot, language)];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: _tap);
  }

  HexSlot _slot(BoardSlot slot, String language) {
    final live = _ready && _pending == null;
    final usable = live && _on;
    switch (slot.id) {
      case 'back':
        return backSlot(language, q: slot.q, r: slot.r);
      case 'flag':
        return HexSlot(
          id: 'flag',
          title: 'DataPipe',
          footer: _on
              ? localized(language, 'вкл', 'on')
              : localized(language, 'выкл', 'off'),
          color: unitPipeColor,
          enabled: _ready,
          busy: _pending == 'flag',
          q: slot.q,
          r: slot.r,
          icon: _on
              ? 'assets/icons/status/flag.svg'
              : 'assets/icons/actions/close.svg',
        );
      case 'editor':
        final policy = pipePolicyOfStored(_io?.pipeYml);
        return HexSlot(
          id: 'editor',
          title: localized(language, 'Редактор', 'Editor'),
          footer: policy == null ? null : pipePolicyLabel(language, policy),
          color: unitPipeColor,
          enabled: usable,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/objects/file.svg',
          center: '.yml',
        );
      case 'import':
        return _action(
          slot,
          language,
          enabled: usable,
          ru: 'Загрузить данные',
          en: 'Upload data',
          icon: 'actions/upload.svg',
        );
      case 'data':
        return _action(
          slot,
          language,
          enabled: usable,
          ru: 'Данные',
          en: 'Data',
          icon: 'objects/fridge.svg',
        );
      case 'export':
        return _action(
          slot,
          language,
          enabled: usable,
          ru: 'Выгрузить данные',
          en: 'Download data',
          icon: 'actions/download.svg',
        );
      case 'clear':
        return _action(
          slot,
          language,
          enabled: usable,
          ru: 'Удалить все данные',
          en: 'Delete all data',
          icon: 'actions/trash.svg',
          color: errorColor,
        );
      case 'confirm':
        return HexSlot(
          id: 'confirm',
          title: localized(language, 'Удалить все данные', 'Delete all data'),
          color: errorColor,
          busy: _pending == 'confirm',
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/actions/trash.svg',
        );
    }
    return HexSlot(
      id: slot.id,
      title: slot.id,
      color: unitPipeColor,
      q: slot.q,
      r: slot.r,
    );
  }

  HexSlot _action(
    BoardSlot slot,
    String language, {
    required bool enabled,
    required String ru,
    required String en,
    required String icon,
    Color color = unitPipeColor,
  }) {
    return HexSlot(
      id: slot.id,
      title: localized(language, ru, en),
      footer: _done == slot.id ? localized(language, 'готово', 'done') : null,
      color: color,
      enabled: enabled,
      busy: _pending == slot.id,
      q: slot.q,
      r: slot.r,
      icon: 'assets/icons/$icon',
    );
  }

  Future<void> _tap(String id) async {
    switch (id) {
      case 'back':
        if (_confirming && _pending == null) {
          setState(() => _confirming = false);
        } else {
          popOrHome(context);
        }
      case 'error':
        setState(() => _open = true);
      case 'data':
        if (!_ready || !_on || _pending != null) return;
        final policy = pipePolicyOfStored(_io?.pipeYml) ?? 'LastValue';
        context.push('/units/pipe/${widget.uuid}/data?type=$policy');
      case 'flag':
        await _toggle();
      case 'editor':
        if (_ready && _on && _pending == null) {
          final path = GoRouterState.of(context).uri.path;
          await context.push('$path/editor');
          if (mounted) await _load();
        }
      case 'import':
        await _importData();
      case 'export':
        await _exportData();
      case 'clear':
        if (_ready && _on && _pending == null) {
          setState(() => _confirming = true);
        }
      case 'confirm':
        await _clear();
    }
  }

  /// Runs [job] with the cell busy. A refusal goes to the error cell.
  Future<bool> _run(String id, Future<void> Function() job) async {
    if (_pending != null) return false;
    setState(() {
      _pending = id;
      _failure = null;
      _open = false;
    });
    try {
      await job();
      if (!mounted) return false;
      setState(() => _pending = null);
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        _pending = null;
        _failure = '$error';
      });
      return false;
    }
  }

  void _flash(String id) {
    _doneTimer?.cancel();
    setState(() => _done = id);
    _doneTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _done = null);
    });
  }

  Future<void> _toggle() async {
    final io = _io;
    if (io == null || !_ready) return;
    final model = AppScope.of(context);
    UnitIo? saved;
    await _run('flag', () async {
      saved = await model.updateUnitIo(widget.uuid, {
        'is_data_pipe_active': !io.pipeActive,
      });
    });
    final next = saved;
    if (next != null && mounted) setState(() => _io = next);
  }

  Future<void> _importData() async {
    if (!_ready || !_on || _pending != null) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    Uint8List? file;
    try {
      file = await model.files.pick(
        dialogTitle: localized(language, 'CSV с данными', 'CSV with data'),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = '$error');
      return;
    }
    if (file == null || !mounted) return;
    final picked = file;
    final sent = await _run(
      'import',
      () => model.uploadPipeCsv(widget.uuid, picked),
    );
    if (sent) _flash('import');
  }

  Future<void> _exportData() async {
    if (!_ready || !_on || _pending != null) return;
    final model = AppScope.of(context);
    var saved = false;
    final stem = pipeFileStem(_io?.topic ?? '', 'data_pipe');
    final finished = await _run('export', () async {
      // The backend answers with a zip that holds the csv.
      final bytes = await model.pipeCsv(widget.uuid);
      saved = await model.saveBytes('$stem.zip', bytes);
    });
    if (finished && saved) _flash('export');
  }

  Future<void> _clear() async {
    if (!_ready || !_on) return;
    final model = AppScope.of(context);
    final cleared = await _run(
      'confirm',
      () => model.deletePipeData(widget.uuid),
    );
    if (!mounted) return;
    if (cleared) {
      setState(() => _confirming = false);
      _flash('clear');
    }
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    try {
      final io = await model.readUnitIo(widget.uuid);
      if (!mounted) return;
      setState(() {
        _io = io;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}
