import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../dashboards/dashboard.dart';
import '../../dashboards/dashboard_control_values.dart';
import '../../dashboards/dashboard_shortcut.dart';
import '../../hive/hex_scene.dart' show addColor, errorColor;
import '../../locale/languages.dart';
import '../code/editor_text_field.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_switch.dart';

Color? dashboardCommandColor(String? value) =>
    value != null && dashboardColorValid(value)
    ? Color(0xFF000000 | int.parse(value.substring(1), radix: 16))
    : null;

class DashboardControlTile extends StatefulWidget {
  const DashboardControlTile({
    required this.model,
    required this.language,
    required this.control,
    required this.tileUuid,
    this.dashboardUuid,
    this.enabled = true,
    this.preview = false,
    this.onSent,
    super.key,
  });

  final AppModel model;
  final String language;
  final DashboardControl control;
  final String tileUuid;
  final String? dashboardUuid;
  final bool enabled;
  final bool preview;
  final VoidCallback? onSent;

  @override
  State<DashboardControlTile> createState() => _DashboardControlTileState();
}

class _DashboardControlTileState extends State<DashboardControlTile> {
  static const _confirmationDuration = Duration(milliseconds: 900);
  static const _surfaceShape = BeveledRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(6)),
  );
  Timer? _confirmation;
  StreamSubscription<({String scope, DashboardShortcutTarget target})>?
  _shortcutActivations;
  bool _pending = false;
  int? _sent;
  String? _error;
  bool _confirmed = false;
  var _generation = 0;
  late double _number = widget.control.number?.initial ?? 0;
  TextEditingController? _message;
  bool _messageInvalid = false;
  bool _hex = true;

  String _t(String ru, String en) => localized(widget.language, ru, en);

  bool get _enabled =>
      widget.enabled && !_pending && (widget.preview || widget.model.signedIn);

  @override
  void initState() {
    super.initState();
    _listenForShortcuts();
  }

  @override
  void didUpdateWidget(DashboardControlTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model != widget.model ||
        oldWidget.dashboardUuid != widget.dashboardUuid ||
        oldWidget.preview != widget.preview) {
      unawaited(_shortcutActivations?.cancel());
      _listenForShortcuts();
    }
    if (oldWidget.model == widget.model &&
        oldWidget.dashboardUuid == widget.dashboardUuid &&
        oldWidget.tileUuid == widget.tileUuid &&
        oldWidget.preview == widget.preview &&
        (oldWidget.control == widget.control ||
            jsonEncode(oldWidget.control.toJson()) ==
                jsonEncode(widget.control.toJson()))) {
      return;
    }
    _generation++;
    _confirmation?.cancel();
    _sent = null;
    _pending = false;
    _error = null;
    _confirmed = false;
    _number = widget.control.number?.initial ?? 0;
    _message?.clear();
    _messageInvalid = false;
    _hex = true;
  }

  @override
  void dispose() {
    unawaited(_shortcutActivations?.cancel());
    _confirmation?.cancel();
    _message?.dispose();
    super.dispose();
  }

  void _listenForShortcuts() {
    _shortcutActivations = widget.preview || widget.dashboardUuid == null
        ? null
        : widget.model.dashboardShortcutActivations.listen(_highlightShortcut);
  }

  void _highlightShortcut(
    ({String scope, DashboardShortcutTarget target}) activation,
  ) {
    final target = activation.target;
    if (!mounted ||
        widget.dashboardUuid != target.dashboardUuid ||
        widget.tileUuid != target.tileUuid ||
        widget.model.controlScope != activation.scope ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final control = widget.control;
    final matching = control.buttons.indexed
        .where((entry) {
          return dashboardControlButtonFingerprint(control, entry.$2) ==
              target.fingerprint;
        })
        .take(2)
        .toList();
    if (matching.length == 1) _confirm(matching.single.$1);
  }

  void _confirm(int? index) {
    _confirmation?.cancel();
    setState(() {
      _sent = index;
      _confirmed = true;
      _error = null;
    });
    _confirmation = Timer(_confirmationDuration, () {
      if (mounted) setState(() => _confirmed = false);
    });
  }

  Future<void> _send({int? index, double? number, String? message}) async {
    if (!_enabled) return;
    if (widget.preview) {
      _confirm(index);
      return;
    }
    final model = widget.model;
    final scope = model.controlScope;
    if (scope == null) return;
    final control = widget.control;
    final tileUuid = widget.tileUuid;
    final Future<void> Function() send;
    if (control.mode == dashboardFirmwareUpdateMode) {
      send = () => model.fireDashboardFirmwareUpdate(
        scope,
        tileUuid,
        control.unitIoUuid,
      );
    } else {
      final button = index == null ? null : control.buttons[index];
      final range = control.number;
      final payload =
          button?.payload ??
          message ??
          (number != null && range != null
              ? dashboardControlNumberPayload(range, number)
              : null);
      if (payload == null) return;
      final action = button == null
          ? (number == null ? 'message' : 'number')
          : dashboardControlButtonFingerprint(control, button);
      send = () => model.fireDashboardControl(
        scope,
        tileUuid,
        action,
        control.unitIoUuid,
        payload,
      );
    }
    final generation = _generation;
    _confirmation?.cancel();
    setState(() {
      _pending = true;
      _error = null;
      _confirmed = false;
    });
    try {
      await send();
      if (mounted && generation == _generation && model.controlScope == scope) {
        _confirm(index);
        widget.onSent?.call();
      }
    } catch (error) {
      if (mounted && generation == _generation && model.controlScope == scope) {
        setState(() {
          _error = '$error';
          _confirmed = false;
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _pending = false);
      }
    }
  }

  Widget _commandButton(
    String label,
    VoidCallback? onPressed, {
    double? minimumHeight,
    Color? color,
    bool confirmed = false,
    bool compact = false,
    int maxLines = 2,
  }) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final foreground = color == null
        ? onSurface
        : color.computeLuminance() > .179
        ? Colors.black
        : Colors.white;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          shape: _surfaceShape,
          side: confirmed
              ? const BorderSide(color: addColor, width: 2)
              : BorderSide(color: color ?? workspaceBorder),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 10,
            vertical: compact ? 3 : 6,
          ),
          minimumSize: Size(0, minimumHeight ?? (compact ? 30 : 38)),
          tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
          foregroundColor: foreground,
          backgroundColor: color ?? Colors.white.withValues(alpha: .065),
          disabledBackgroundColor: color?.withValues(alpha: .18),
          textStyle: TextStyle(
            fontSize: compact ? 14 : 16,
            height: 1.15,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buttons(BoxConstraints constraints, {required bool compact}) {
    final buttons = widget.control.buttons;
    if (buttons.length == 1) {
      final button = buttons.single;
      return _singleCommandButton(
        button.label,
        () => _send(index: 0),
        constraints,
        color: dashboardCommandColor(button.color),
        confirmed: _confirmed && _sent == 0,
        compact: compact,
      );
    }
    const gap = 6.0;
    final available = constraints.maxWidth - 12;
    final minButtonWidth = compact ? 72 : 135;
    final columns = ((available + gap) / (minButtonWidth + gap)).floor().clamp(
      1,
      buttons.length.clamp(1, 4),
    );
    final width = (available - (columns - 1) * gap) / columns;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final (index, button) in buttons.indexed)
          SizedBox(
            width: width.clamp(1, constraints.maxWidth).toDouble(),
            child: _commandButton(
              button.label,
              _enabled ? () => _send(index: index) : null,
              color: dashboardCommandColor(button.color),
              confirmed: _confirmed && _sent == index,
              compact: compact,
            ),
          ),
      ],
    );
  }

  Widget _singleCommandButton(
    String label,
    VoidCallback onPressed,
    BoxConstraints constraints, {
    Color? color,
    required bool confirmed,
    required bool compact,
  }) => _commandButton(
    label,
    _enabled ? onPressed : null,
    minimumHeight: (constraints.maxHeight - 14).clamp(38, 84).toDouble(),
    color: color,
    confirmed: confirmed,
    compact: compact,
  );

  Widget _toggle() {
    final buttons = widget.control.buttons;
    final active = _sent == 1;
    final target = buttons[active ? 0 : 1].label;
    return Row(
      children: [
        Expanded(
          child: Text(
            _sent == null
                ? _t('Переключатель', 'Switch')
                : buttons[_sent!].label,
            style: const TextStyle(fontSize: 16),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Tooltip(
          message: target,
          child: Semantics(
            label: target,
            child: WorkspaceSwitch(
              value: active,
              activeThumbColor:
                  dashboardCommandColor(buttons[1].color) ?? addColor,
              inactiveThumbColor: dashboardCommandColor(buttons[0].color),
              onChanged: _enabled
                  ? (value) => _send(index: value ? 1 : 0)
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _select() => DropdownButtonHideUnderline(
    child: DropdownButton<int>(
      isExpanded: true,
      value: _sent,
      hint: Text(_t('Выбрать команду', 'Choose a command')),
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      style: TextStyle(
        fontSize: 16,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      items: [
        for (final (index, button) in widget.control.buttons.indexed)
          DropdownMenuItem(value: index, child: _selectLabel(button)),
      ],
      onChanged: _enabled
          ? (index) {
              if (index != null) _send(index: index);
            }
          : null,
    ),
  );

  Widget _selectLabel(DashboardControlButton button) {
    final color = dashboardCommandColor(button.color);
    final label = Text(button.label, overflow: TextOverflow.ellipsis);
    if (color == null) return label;
    return Row(
      spacing: 8,
      children: [
        SizedBox.square(
          dimension: 12,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        Flexible(child: label),
      ],
    );
  }

  Widget _stepper(DashboardControlNumber range, {required bool compact}) {
    final value = _number.clamp(range.minimum, range.maximum).toDouble();
    final style = compact
        ? IconButton.styleFrom(
            minimumSize: const Size.square(32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.zero,
          )
        : null;
    void choose(double next) {
      final snapped = snapDashboardControlNumber(range, next);
      if (snapped != _number) setState(() => _number = snapped);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: _t('Уменьшить', 'Decrease'),
              style: style,
              onPressed: _enabled && value > range.minimum
                  ? () => choose(value - range.step)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            Expanded(
              child: Text(
                range.integer ? value.round().toString() : value.toString(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: _t('Увеличить', 'Increase'),
              style: style,
              onPressed: _enabled && value < range.maximum
                  ? () => choose(value + range.step)
                  : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        if (!compact)
          SliderTheme(
            data: SliderTheme.of(context).copyWith(trackHeight: 3),
            child: Slider(
              min: range.minimum,
              max: range.maximum,
              value: value,
              semanticFormatterCallback: (value) =>
                  dashboardControlNumberPayload(range, value),
              onChanged: _enabled ? choose : null,
            ),
          ),
        _commandButton(
          _t('Отправить', 'Send'),
          _enabled ? () => _send(number: value) : null,
          minimumHeight: compact ? 34 : null,
          compact: compact,
          maxLines: 1,
        ),
      ],
    );
  }

  Widget _messageInput(
    String codec, {
    required bool compact,
    required bool inlineFormat,
  }) {
    final controller = _message ??= TextEditingController();
    Future<void> send() async {
      final String payload;
      try {
        payload = dashboardControlMessagePayload(
          controller.text,
          codec,
          hex: _hex,
        );
      } on FormatException {
        _confirmation?.cancel();
        setState(() {
          _error = null;
          _confirmed = false;
          _messageInvalid = true;
        });
        return;
      }
      if (_messageInvalid) setState(() => _messageInvalid = false);
      await _send(message: payload);
    }

    final raw = codec == 'raw';
    final format = raw
        ? DropdownButtonHideUnderline(
            child: DropdownButton<bool>(
              isDense: compact,
              value: _hex,
              onChanged: _enabled
                  ? (value) {
                      if (value != null) {
                        setState(() {
                          _hex = value;
                          _messageInvalid = false;
                        });
                      }
                    }
                  : null,
              items: const [
                DropdownMenuItem(value: true, child: Text('HEX')),
                DropdownMenuItem(value: false, child: Text('Base64')),
              ],
            ),
          )
        : null;
    final sendButton = _commandButton(
      _t('Отправить', 'Send'),
      _enabled ? send : null,
      minimumHeight: compact ? 34 : null,
      compact: compact,
      maxLines: 1,
    );
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
      borderSide: BorderSide(color: workspaceBorder),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (!inlineFormat && format != null)
          Align(alignment: AlignmentDirectional.centerStart, child: format),
        EditorTextField(
          controller: controller,
          enabled: _enabled,
          minLines: 1,
          maxLines: compact ? 2 : 4,
          maxLength: dashboardControlMaxPayloadBytes * 3,
          autocorrect: !raw,
          enableSuggestions: !raw,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          onChanged: (_) {
            if (_messageInvalid) setState(() => _messageInvalid = false);
          },
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            border: border,
            enabledBorder: border,
            disabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: const BorderSide(color: workspaceSecondary),
            ),
            errorBorder: border.copyWith(
              borderSide: const BorderSide(color: errorColor),
            ),
            focusedErrorBorder: border.copyWith(
              borderSide: const BorderSide(color: errorColor),
            ),
            isDense: true,
            isCollapsed: false,
            contentPadding: compact
                ? const EdgeInsets.symmetric(vertical: 7, horizontal: 8)
                : const EdgeInsets.all(10),
            counterText: '',
            errorMaxLines: 3,
            errorText: _messageInvalid
                ? _t(
                    'Проверьте формат и длину сообщения.',
                    'Check the message format and length.',
                  )
                : null,
            hintText: switch (codec) {
              'json' => 'JSON',
              'raw' => _hex ? '00 FF' : 'Base64',
              _ => _t('Сообщение', 'Message'),
            },
          ),
        ),
        if (inlineFormat && format != null)
          Row(
            spacing: 8,
            children: [
              format,
              Expanded(child: sendButton),
            ],
          )
        else
          sendButton,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(primary: workspaceSecondary),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final control = widget.control;
          final range = control.number;
          final codec = control.messageCodec;
          final compact = constraints.maxHeight < 150;
          final command = switch (control.mode) {
            dashboardFirmwareUpdateMode => _singleCommandButton(
              'Update firmware',
              _send,
              constraints,
              confirmed: _confirmed,
              compact: compact,
            ),
            'toggle' when control.buttons.length == 2 => _toggle(),
            'select' when control.buttons.isNotEmpty => _select(),
            'number' when range != null && dashboardControlNumberValid(range) =>
              _stepper(range, compact: compact),
            'message' when codec != null => _messageInput(
              codec,
              compact: compact,
              inlineFormat: compact && constraints.maxWidth >= 170,
            ),
            _ => _buttons(constraints, compact: compact),
          };
          return Semantics(
            liveRegion: _confirmed,
            value: _confirmed ? _t('Отправлено', 'Sent') : null,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: _confirmed
                    ? _surfaceShape.copyWith(
                        side: const BorderSide(color: addColor),
                      )
                    : _surfaceShape,
                color: _confirmed
                    ? addColor.withValues(alpha: .14)
                    : Colors.transparent,
              ),
              child: Center(
                child: SingleChildScrollView(
                  primary: false,
                  padding: EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: compact ? 3 : 6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      command,
                      if (_pending)
                        const LinearProgressIndicator(minHeight: 2)
                      else if (_error case final error?)
                        CatalogError(language: widget.language, error: error),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
