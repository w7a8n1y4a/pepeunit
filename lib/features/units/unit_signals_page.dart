import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../desktop/desktop_channel.dart';
import '../../hive/hex_motion.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../../units/unit_signal.dart';
import '../../units/unit_view.dart';
import '../hex_page.dart';
import '../network/network_chrome.dart';
import 'signal_editor.dart';
import 'units_chrome.dart';

String unitSignalsPath(String unit, String input) =>
    '/units/$unit/io/$input/signals';

class UnitSignalsPage extends StatefulWidget {
  const UnitSignalsPage({
    required this.tick,
    required this.unit,
    required this.input,
    super.key,
  });

  final int tick;
  final String unit;
  final String input;

  @override
  State<UnitSignalsPage> createState() => _UnitSignalsPageState();
}

class _UnitSignalsPageState extends State<UnitSignalsPage> {
  String? _scope;
  Unit? _unit;
  SignalInput? _input;
  List<UnitSignal> _commands = const [];
  ({UnitSignal signal, bool saved})? _editor;
  String? _pending;
  String? _failure;
  HexEcho? _echo;
  bool _loading = false;
  bool _editing = false;
  bool _failureOpen = false;
  int _page = 0;
  Timer? _firmwarePoll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final scope = model.signalScope;
    if (scope == _scope) return;
    _scope = scope;
    _firmwarePoll?.cancel();
    _unit = null;
    _input = null;
    _commands = const [];
    _editor = null;
    _pending = null;
    _failure = null;
    _editing = false;
    _failureOpen = false;
    _page = 0;
    _loading = scope != null;
    if (scope != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scope == scope) _load(model, scope);
      });
    }
  }

  @override
  void didUpdateWidget(UnitSignalsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tick != widget.tick) _page = 0;
  }

  @override
  void dispose() {
    _firmwarePoll?.cancel();
    super.dispose();
  }

  Future<void> _load(AppModel model, String scope) async {
    try {
      final unit = await model.readUnit(widget.unit);
      if (!mounted || model.signalScope != scope) return;
      final io = await model.readUnitIo(widget.input);
      if (!mounted || model.signalScope != scope) return;
      final input =
          io.unitUuid == unit.uuid && canSignalInput(io, model.target?.userUuid)
          ? SignalInput.forUnit(unit, io)
          : null;
      setState(() {
        _unit = unit;
        _input = input;
      });
      final commands = input == null
          ? const <UnitSignal>[]
          : await model.loadSignals(scope, input);
      if (!mounted || model.signalScope != scope) return;
      setState(() {
        _commands = commands;
        _loading = false;
        if (commands.isEmpty &&
            (!isNativeDesktop ||
                !signalPresetCommands.containsKey(input?.topic))) {
          _editing = false;
        }
      });
    } catch (error) {
      if (!mounted || model.signalScope != scope) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final scope = model.signalScope;
    final input = _input;
    final preset = input?.preset(language);
    final signals = {
      'signal:${preset?.id}': ?preset,
      for (final signal in _commands) 'signal:${signal.id}': signal,
    };
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = tailBoard(
      tick: widget.tick,
      page: _page,
      wide: wide,
      head: [
        if (!_loading && input != null && !input.fixed) 'compose',
        if (!_loading &&
            (_commands.isNotEmpty || (preset != null && isNativeDesktop)))
          'edit',
      ],
      ids: [if (signals.isEmpty) 'empty' else ...signals.keys],
    );
    final slots = [
      for (final slot in board.slots)
        _slot(slot, board, model, signals[slot.id]),
    ];
    final background = model.backgroundSignalFailure;
    appendError(
      slots,
      message:
          _failure ?? (background?.scope == scope ? background?.error : null),
      open: _failureOpen,
      language: language,
      wide: wide,
    );
    final scene = HexPage(
      slots: slots,
      onTap: (id) => _tap(id, model, signals[id], input),
      echo: _echo,
      frame: (scene) => ScopeFrame(
        scope: widget.tick,
        canZoomIn: board.canZoomIn,
        path: unitSignalsPath(widget.unit, widget.input),
        child: scene,
      ),
    );
    final editor = _editor;
    if (editor == null || scope == null) return scene;
    return Stack(
      children: [
        scene,
        SignalEditor(
          scope: scope,
          signal: editor.signal,
          saved: editor.saved,
          onClose: () => setState(() => _editor = null),
          onSaved: () {
            setState(() {
              _editor = null;
              _loading = true;
              _failure = null;
              _failureOpen = false;
            });
            unawaited(_load(model, scope));
          },
          onSent: () => setState(() => _echo = HexEcho(ok: true)),
        ),
      ],
    );
  }

  HexSlot _slot(
    BoardSlot slot,
    NetworkBoard board,
    AppModel model,
    UnitSignal? signal,
  ) {
    final language = model.vault.language;
    String label(String ru, String en) => localized(language, ru, en);
    if (slot.id == 'back') return backSlot(language, q: slot.q, r: slot.r);
    if (signal != null) {
      final bound = signal.withShortcut(model.signalShortcut(signal.id));
      final failed = model.failedDesktopShortcuts.contains(bound.shortcutId);
      return HexSlot(
        id: slot.id,
        hint: 'signal',
        title: signal.name,
        footer: failed
            ? label('Хоткей недоступен', 'Shortcut unavailable')
            : bound.shortcut ??
                  (signal.firmware && _unit?.firmwareStatus != null
                      ? firmwareStatusLabel(language, _unit!.firmwareStatus)
                      : null),
        q: slot.q,
        r: slot.r,
        color: failed ? errorColor : unitIoColor,
        icon: signal.firmware
            ? 'assets/icons/actions/updates.svg'
            : 'assets/icons/actions/send.svg',
        enabled: !_editing || !signal.isPreset || isNativeDesktop,
        busy: _pending == signal.id,
      );
    }
    if (slot.id == 'prev' || slot.id == 'next') {
      final previous = slot.id == 'prev';
      return pageStepSlot(
        id: slot.id,
        left: previous,
        language: language,
        q: slot.q,
        r: slot.r,
        color: unitIoColor,
        page: board.page,
        pages: board.pages,
        enabled: previous ? board.page > 0 : board.page < board.pages - 1,
        onTap: () => setState(() => _page = board.page + (previous ? -1 : 1)),
      );
    }
    final (title, icon, color) = switch (slot.id) {
      'compose' => (
        label('Новый сигнал', 'New signal'),
        'actions/plus.svg',
        addColor,
      ),
      'edit' =>
        _editing
            ? (label('Готово', 'Done'), 'actions/check.svg', addColor)
            : (
                label('Редактировать', 'Edit'),
                'actions/settings.svg',
                unitIoColor,
              ),
      _ => (
        !model.signedIn
            ? model.notSignedIn
            : _loading
            ? label('Сигналы', 'Signals')
            : label('Нет сигналов', 'No signals'),
        null,
        hexMuted,
      ),
    };
    return HexSlot(
      id: slot.id,
      title: title,
      q: slot.q,
      r: slot.r,
      color: color,
      icon: icon == null ? null : 'assets/icons/$icon',
      tappable: slot.id != 'empty',
      busy: slot.id == 'empty' && _loading,
    );
  }

  Future<void> _tap(
    String id,
    AppModel model,
    UnitSignal? signal,
    SignalInput? input,
  ) async {
    final scope = model.signalScope;
    if (signal != null && scope != null) {
      if (_editing) {
        if (signal.isPreset && !isNativeDesktop) return;
        setState(
          () => _editor = (
            signal: signal.withShortcut(model.signalShortcut(signal.id)),
            saved: !signal.isPreset,
          ),
        );
      } else {
        await _send(model, scope, signal);
      }
      return;
    }
    switch (id) {
      case 'back':
        if (context.canPop()) {
          popOrHome(context);
        } else {
          context.go('/units/${widget.unit}/io/${widget.input}');
        }
      case 'error':
        setState(() => _failureOpen = true);
      case 'edit':
        setState(() => _editing = !_editing);
      case 'compose':
        if (input == null || scope == null || input.fixed) return;
        setState(
          () => _editor = (
            signal: UnitSignal(
              id: UnitSignal.newId(),
              input: input,
              name: '',
              payload: '',
            ),
            saved: false,
          ),
        );
    }
  }

  Future<void> _send(AppModel model, String scope, UnitSignal signal) async {
    if (_pending != null) return;
    setState(() {
      _pending = signal.id;
      _failure = null;
      _failureOpen = false;
    });
    try {
      await model.fireSignal(scope, signal);
      if (!mounted || model.signalScope != scope) return;
      setState(() => _echo = HexEcho(ok: true));
      if (signal.firmware) _watchFirmware(model, scope);
    } catch (error) {
      if (mounted && model.signalScope == scope) {
        setState(() {
          _failure = '$error';
          _echo = HexEcho(ok: false);
        });
      }
    } finally {
      if (mounted && model.signalScope == scope) {
        setState(() => _pending = null);
      }
    }
  }

  void _watchFirmware(AppModel model, String scope) {
    _firmwarePoll?.cancel();
    var checks = 0;
    var checking = false;
    late final Timer poll;
    Future<void> check() async {
      if (checking || _firmwarePoll != poll) return;
      if (++checks > 6 || !mounted || model.signalScope != scope) {
        poll.cancel();
        return;
      }
      checking = true;
      try {
        final unit = await model.readUnit(widget.unit);
        if (!mounted || model.signalScope != scope || _firmwarePoll != poll) {
          return;
        }
        setState(() => _unit = unit);
        if (unit.firmwareStatus != 'RequestSent') poll.cancel();
      } on Exception {
        // A temporary read failure leaves the next status check scheduled.
      } finally {
        checking = false;
      }
    }

    poll = Timer.periodic(const Duration(seconds: 10), (_) => check());
    _firmwarePoll = poll;
    unawaited(check());
  }
}
