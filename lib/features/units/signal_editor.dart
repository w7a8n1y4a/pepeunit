import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../desktop/desktop_channel.dart';
import '../../hive/hex_scene.dart';
import '../../locale/languages.dart';
import '../../units/unit_signal.dart';
import '../code/code_highlight.dart';
import '../code/code_modal.dart';
import '../code/code_panel.dart';
import '../code/code_view.dart';
import 'units_chrome.dart';

class SignalEditor extends StatefulWidget {
  const SignalEditor({
    required this.scope,
    required this.signal,
    required this.saved,
    required this.onClose,
    required this.onSaved,
    required this.onSent,
    super.key,
  });

  final String scope;
  final UnitSignal signal;
  final bool saved;
  final VoidCallback onClose;
  final VoidCallback onSaved;
  final VoidCallback onSent;

  @override
  State<SignalEditor> createState() => _SignalEditorState();
}

class _SignalEditorState extends State<SignalEditor> with CodePanelState {
  late final _name = TextEditingController(text: widget.signal.name);
  late final _shortcut = TextEditingController(text: widget.signal.shortcut);
  late final _payload = CodeController(text: widget.signal.payload);
  bool _sent = false;

  @override
  void dispose() {
    _name.dispose();
    _shortcut.dispose();
    _payload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final input = widget.signal.input;
    final preset = widget.signal.isPreset;
    final firmware = widget.signal.firmware;
    final working = pending != null;
    final changed =
        _name.text != widget.signal.name ||
        _shortcut.text != (widget.signal.shortcut ?? '') ||
        _payload.text != widget.signal.payload;
    final chord = _shortcut.text.trim();
    final invalid = chord.isNotEmpty && normalizeShortcut(chord) == null;
    final failed =
        model.failedDesktopShortcuts.contains(widget.signal.shortcutId) &&
        chord == widget.signal.shortcut;
    final success = _sent && failure == null && !failed;
    return CodeModal(
      fullPage: true,
      title: '${input.unitName} / ${input.topic}',
      color: unitsColor,
      onClose: () {
        if (!working) widget.onClose();
      },
      barrierCloses: !changed && !working,
      text: firmware ? null : _payload.text,
      rows: firmware ? 1 : null,
      copy: () => firmware ? input.topic : _payload.text,
      note:
          failure ??
          (failed
              ? localized(
                  language,
                  'Система не назначила сочетание.',
                  'The system could not register the shortcut.',
                )
              : success
              ? localized(language, 'Отправлено', 'Sent')
              : invalid
              ? localized(language, 'Проверьте сочетание', 'Check the shortcut')
              : null),
      noteColor: success ? addColor : errorColor,
      noteLines: 3,
      stackActions: true,
      actions: (font) => [
        CodeWordButton(
          label: localized(language, 'Сохранить', 'Save'),
          font: font,
          color: addColor,
          enabled: !working && _name.text.trim().isNotEmpty && !invalid,
          busy: pending == 'save',
          onTap: _save,
          hint: 'button-signal-save',
        ),
        if (!firmware)
          CodeWordButton(
            label: localized(language, 'Отправить', 'Send'),
            font: font,
            enabled: !working,
            busy: pending == 'send',
            onTap: _send,
            hint: 'button-signal-send',
          ),
        if (widget.saved && !preset)
          CodeWordButton(
            label: localized(language, 'Удалить', 'Delete'),
            font: font,
            color: errorColor,
            destructive: true,
            enabled: !working,
            busy: pending == 'delete',
            onTap: () => _delete(language),
            hint: 'button-signal-delete',
          ),
      ],
      intro: preset
          ? null
          : (font) => _field(
              font: font,
              controller: _name,
              hint: localized(language, 'Название команды', 'Command name'),
              color: unitsColor,
            ),
      footer: isNativeDesktop
          ? (font) => [
              SizedBox(
                width: MediaQuery.sizeOf(context).width * 0.65,
                child: _field(
                  font: font,
                  controller: _shortcut,
                  hint: localized(
                    language,
                    'Хоткей (Ctrl+Alt+K)',
                    'Shortcut (Ctrl+Alt+K)',
                  ),
                  color: invalid ? errorColor : unitsColor,
                ),
              ),
            ]
          : null,
      body: (_, layout) => firmware
          ? Center(
              child: Text(
                localized(language, 'Обновление прошивки', 'Firmware update'),
              ),
            )
          : preset
          ? CodeView(layout: layout!)
          : CodeEditor(
              controller: _payload,
              layout: layout!,
              onChanged: () => _changed(_payload.text),
            ),
    );
  }

  Widget _field({
    required double font,
    required TextEditingController controller,
    required String hint,
    required Color color,
  }) {
    final border = UnderlineInputBorder(borderSide: BorderSide(color: color));
    return Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: controller,
        autocorrect: false,
        enableSuggestions: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        cursorColor: color,
        style: TextStyle(
          color: Colors.white,
          fontFamily: 'OpenGost Type B',
          fontSize: font,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: hexMuted),
          isCollapsed: false,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          enabledBorder: border,
          focusedBorder: border,
        ),
        onChanged: _changed,
      ),
    );
  }

  void _changed(String _) => setState(() {
    failure = null;
    _sent = false;
  });

  UnitSignal _draft() => UnitSignal(
    id: widget.signal.id,
    input: widget.signal.input,
    name: _name.text.trim(),
    payload: _payload.text,
    shortcut: _shortcut.text,
    stored: widget.signal.stored,
  );

  Future<void> _save() async {
    final model = AppScope.of(context);
    final draft = _draft();
    if (draft.name.isEmpty) return;
    FocusScope.of(context).unfocus();
    if (await work('save', () => model.saveSignal(widget.scope, draft))) {
      widget.onSaved();
    }
  }

  Future<void> _send() async {
    final model = AppScope.of(context);
    final draft = _draft();
    FocusScope.of(context).unfocus();
    setState(() => _sent = false);
    if (await work('send', () => model.fireSignal(widget.scope, draft))) {
      setState(() => _sent = true);
      widget.onSent();
    }
  }

  Future<void> _delete(String language) async {
    final model = AppScope.of(context);
    final confirmed = await showCodeText(
      context,
      title: localized(language, 'Удалить команду?', 'Delete command?'),
      text: widget.signal.name,
      color: errorColor,
      confirmLabel: localized(language, 'Удалить', 'Delete'),
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    if (await work(
      'delete',
      () => model.deleteSignal(widget.scope, widget.signal),
    )) {
      widget.onSaved();
    }
  }
}
