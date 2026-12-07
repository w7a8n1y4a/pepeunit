import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_motion.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../units/unit.dart';
import '../../units/unit_signal.dart';
import '../../units/unit_view.dart';
import '../hex_page.dart';
import '../line_input.dart';
import '../network/network_chrome.dart';
import 'signal_editor.dart';
import 'units_chrome.dart';

String unitControlPath([String? unit, String? input]) => Uri(
  path: '/units/control',
  queryParameters: unit == null ? null : {'unit': unit, 'input': ?input},
).toString();

bool canControlInput(UnitIo io, String? user) =>
    io.input &&
    (!signalPresetCommands.containsKey(io.topic) ||
        unitOwnedBy(io.creatorUuid, user));

class UnitControlPage extends StatefulWidget {
  const UnitControlPage({required this.tick, this.unit, this.input, super.key});

  final int tick;
  final String? unit;
  final String? input;

  @override
  State<UnitControlPage> createState() => _UnitControlPageState();
}

class _UnitControlPageState extends State<UnitControlPage> {
  final _query = TextEditingController();
  String? _scope;
  Unit? _unit;
  List<SignalInput> _inputs = const [];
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
    _inputs = const [];
    _editor = null;
    _pending = null;
    _failure = null;
    _editing = false;
    _failureOpen = false;
    _page = 0;
    _loading = scope != null && widget.unit != null;
    if (_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scope == scope) _load(model, scope!);
      });
    }
  }

  @override
  void didUpdateWidget(UnitControlPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tick != widget.tick) _page = 0;
  }

  @override
  void dispose() {
    _firmwarePoll?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load(AppModel model, String scope) async {
    try {
      final unit = await model.readUnit(widget.unit!);
      if (!mounted || model.signalScope != scope) return;
      final input = widget.input;
      final ios = input == null
          ? await collectPages<UnitIo>(
              limit: model.pageLimit,
              fetch: (offset, limit) async {
                final page = await model.listIos(
                  offset: offset,
                  limit: limit,
                  unitUuid: unit.uuid,
                  types: const ['Input'],
                );
                if (!mounted || model.signalScope != scope) {
                  return (total: 0, items: <UnitIo>[]);
                }
                return (total: page.count, items: page.ios);
              },
            )
          : [await model.readUnitIo(input)];
      if (!mounted || model.signalScope != scope) return;
      final user = model.target?.userUuid;
      setState(() {
        _unit = unit;
        _inputs = [
          for (final io in ios)
            if (io.unitUuid == unit.uuid && canControlInput(io, user))
              SignalInput.forUnit(unit, io),
        ];
        _loading = false;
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
    final root = widget.unit == null;
    final choosingInput = !root && widget.input == null;
    final signedIn = scope != null;
    final query = _query.text.trim().toLowerCase();
    final inputs = [
      for (final input in _inputs)
        if (input.topic.toLowerCase().contains(query)) input,
    ];
    final signals = <String, UnitSignal>{
      for (final input in inputs) input.presetId: ?input.preset(language),
      for (final signal in model.signals)
        if (root ||
            (signal.input.unitUuid == widget.unit &&
                (choosingInput
                    ? signal.id == signal.input.presetId &&
                          inputs.any((input) => input.uuid == signal.input.uuid)
                    : signal.input.uuid == widget.input)))
          signal.id: signal,
    };
    final inputSlots = {
      if (choosingInput)
        for (final input in inputs)
          if (!input.firmware) 'input:${input.uuid}': input,
    };
    final signalSlots = {
      for (final signal in signals.values) 'signal:${signal.id}': signal,
    };
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = tailBoard(
      tick: widget.tick,
      page: _page,
      wide: wide,
      head: [
        if (signedIn && root) 'units',
        if (signedIn && choosingInput) 'query',
        if (signedIn &&
            widget.input != null &&
            inputs.firstOrNull?.firmware == false)
          'compose',
        if (signals.isNotEmpty) 'edit',
      ],
      ids: [
        ...signalSlots.keys,
        ...inputSlots.keys,
        if (signalSlots.isEmpty && inputSlots.isEmpty) 'empty',
      ],
    );
    final slots = [
      for (final slot in board.slots)
        _slot(slot, board, model, inputSlots[slot.id], signalSlots[slot.id]),
    ];
    final background = model.backgroundSignalFailure;
    appendError(
      slots,
      message:
          _failure ??
          (root && background?.scope == scope ? background?.error : null),
      open: _failureOpen,
      language: language,
      wide: wide,
    );
    final scene = HexPage(
      slots: slots,
      onTap: (id) =>
          _tap(id, model, inputSlots[id], signalSlots[id], inputs.firstOrNull),
      echo: _echo,
      frame: (scene) => ScopeFrame(
        scope: widget.tick,
        canZoomIn: board.canZoomIn,
        path: unitControlPath(widget.unit, widget.input),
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
          onSent: () => setState(() => _echo = HexEcho(ok: true)),
        ),
      ],
    );
  }

  HexSlot _slot(
    BoardSlot slot,
    NetworkBoard board,
    AppModel model,
    SignalInput? input,
    UnitSignal? signal,
  ) {
    final language = model.vault.language;
    String label(String ru, String en) => localized(language, ru, en);
    if (slot.id == 'back') return backSlot(language, q: slot.q, r: slot.r);
    if (signal != null) {
      final firmware = signal.input.firmware;
      final failed = model.failedDesktopShortcuts.contains(signal.shortcutId);
      final noAsset = firmware && _unit?.selectedAssetAvailable == false;
      return HexSlot(
        id: slot.id,
        hint: 'signal',
        title: signal.name,
        footerLeft: widget.unit == null
            ? signal.input.unitName
            : signal.input.topic,
        footer: noAsset
            ? label('Нет файла', 'No asset')
            : failed
            ? label('Хоткей недоступен', 'Shortcut unavailable')
            : signal.shortcut ??
                  (firmware && _unit?.firmwareStatus != null
                      ? firmwareStatusLabel(language, _unit!.firmwareStatus)
                      : null),
        q: slot.q,
        r: slot.r,
        color: failed ? errorColor : unitsColor,
        icon: firmware
            ? 'assets/icons/actions/updates.svg'
            : 'assets/icons/actions/send.svg',
        enabled: _editing || !noAsset,
        busy: _pending == signal.id,
      );
    }
    if (input != null) {
      return HexSlot(
        id: slot.id,
        hint: 'input',
        title: input.topic,
        q: slot.q,
        r: slot.r,
        color: unitIoColor,
        icon: unitIoIcon(true),
      );
    }
    final (title, icon, color) = switch (slot.id) {
      'units' => (
        label('Выбрать аппарат', 'Choose unit'),
        'sections/micro.svg',
        unitsColor,
      ),
      'compose' => (
        label('Новое сообщение', 'New message'),
        'actions/plus.svg',
        addColor,
      ),
      'edit' =>
        _editing
            ? (label('Готово', 'Done'), 'actions/check.svg', addColor)
            : (
                label('Редактировать', 'Edit'),
                'actions/settings.svg',
                unitsColor,
              ),
      'query' => (label('Поиск входов', 'Find inputs'), null, unitIoColor),
      _ => (
        !model.signedIn
            ? model.notSignedIn
            : _loading
            ? label('Входы аппарата', 'Unit inputs')
            : widget.unit == null
            ? label('Нет команд', 'No commands')
            : label('Пусто', 'Empty'),
        null,
        hexMuted,
      ),
    };
    if (slot.id == 'prev' || slot.id == 'next') {
      final previous = slot.id == 'prev';
      return pageStepSlot(
        id: slot.id,
        left: previous,
        language: language,
        q: slot.q,
        r: slot.r,
        color: unitsColor,
        page: board.page,
        pages: board.pages,
        enabled: previous ? board.page > 0 : board.page < board.pages - 1,
        onTap: () => setState(() => _page = board.page + (previous ? -1 : 1)),
      );
    }
    return HexSlot(
      id: slot.id,
      title: title,
      q: slot.q,
      r: slot.r,
      color: color,
      icon: icon == null ? null : 'assets/icons/$icon',
      tappable: slot.id != 'empty',
      busy: slot.id == 'empty' && _loading,
      body: slot.id == 'query'
          ? FractionallySizedBox(
              widthFactor: 0.72,
              child: LineInput(
                color: unitIoColor,
                controller: _query,
                hint: label('Имя топика', 'Topic name'),
                onChanged: (_) => setState(() => _page = 0),
              ),
            )
          : null,
    );
  }

  Future<void> _tap(
    String id,
    AppModel model,
    SignalInput? input,
    UnitSignal? signal,
    SignalInput? selected,
  ) async {
    final scope = model.signalScope;
    if (signal != null && scope != null) {
      if (_editing) {
        final saved = model.signals.any((item) => item.id == signal.id);
        setState(() => _editor = (signal: signal, saved: saved));
      } else {
        await _send(model, scope, signal);
      }
      return;
    }
    if (input != null) {
      context.push(unitControlPath(input.unitUuid, input.uuid));
      return;
    }
    switch (id) {
      case 'back':
        if (context.canPop()) {
          popOrHome(context);
        } else {
          context.go(
            widget.input != null
                ? unitControlPath(widget.unit)
                : widget.unit != null
                ? unitControlPath()
                : '/units',
          );
        }
      case 'error':
        setState(() => _failureOpen = true);
      case 'units':
        final unit = await openPick<String>(context, '/units/pick?inputs=1');
        if (mounted && unit != null && model.signalScope == scope) {
          context.push(unitControlPath(unit));
        }
      case 'edit':
        setState(() => _editing = !_editing);
      case 'compose':
        if (selected == null || scope == null) return;
        setState(() {
          _editor = (
            signal: UnitSignal(
              id: UnitSignal.newId(),
              input: selected,
              name: '',
              payload: selected.preset(model.vault.language)?.payload ?? '',
            ),
            saved: false,
          );
        });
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
      if (signal.input.firmware && widget.unit != null) {
        _watchFirmware(model, scope, signal.input.unitUuid);
      }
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

  void _watchFirmware(AppModel model, String scope, String unitUuid) {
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
        final unit = await model.readUnit(unitUuid);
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
