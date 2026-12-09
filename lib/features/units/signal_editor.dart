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
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'units_chrome.dart';

class SignalEditor extends StatefulWidget {
  const SignalEditor({
    required this.scope,
    required this.signal,
    required this.saved,
    required this.onClose,
    required this.onSaved,
    required this.onSent,
    required this.embedded,
    super.key,
  });

  final String scope;
  final UnitSignal signal;
  final bool saved;
  final VoidCallback onClose;
  final VoidCallback onSaved;
  final VoidCallback onSent;
  final bool embedded;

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
    final title = preset || widget.saved
        ? localized(language, 'Редактирование сигнала', 'Edit signal')
        : localized(language, 'Новый сигнал', 'New signal');
    final chord = _shortcut.text.trim();
    final invalid = chord.isNotEmpty && normalizeShortcut(chord) == null;
    final failed =
        model.failedDesktopShortcuts.contains(widget.signal.shortcutId) &&
        chord == widget.signal.shortcut;
    final (notice, tone) = switch ((failure, invalid, failed, _sent)) {
      (final String message, _, _, _) => (message, WorkspaceStatusTone.error),
      (_, true, _, _) => (
        localized(
          language,
          'Проверьте сочетание клавиш',
          'Check the keyboard shortcut',
        ),
        WorkspaceStatusTone.warning,
      ),
      (_, _, true, _) => (
        localized(
          language,
          'Система не назначила сочетание клавиш.',
          'The system could not register the keyboard shortcut.',
        ),
        WorkspaceStatusTone.warning,
      ),
      (_, _, _, true) => (
        localized(language, 'Отправлено', 'Sent'),
        WorkspaceStatusTone.success,
      ),
      _ => (null, WorkspaceStatusTone.neutral),
    };
    final form = WorkspaceSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (widget.embedded)
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                CatalogButton(
                  label: localized(
                    language,
                    'Назад к сигналам',
                    'Back to signals',
                  ),
                  icon: Icons.arrow_back,
                  iconOnly: true,
                  hint: 'back',
                  onPressed: working ? null : widget.onClose,
                ),
              ],
            ),
          if (preset)
            Text(
              widget.signal.name,
              style: Theme.of(context).textTheme.titleMedium,
            )
          else
            _field(
              controller: _name,
              label: localized(language, 'Название сигнала', 'Signal name'),
              enabled: !working,
            ),
          if (!firmware)
            SizedBox(
              height: preset ? 132 : 248,
              child: CodeModal(
                title: localized(language, 'Сообщение', 'Message'),
                color: unitsColor,
                embedded: true,
                minFont: 14,
                minCodeFont: 15,
                noteLines: 0,
                text: _payload.text,
                copy: () => _payload.text,
                body: (_, layout) => preset
                    ? CodeView(layout: layout!)
                    : AbsorbPointer(
                        absorbing: working,
                        child: CodeEditor(
                          controller: _payload,
                          layout: layout!,
                          onChanged: () => _changed(_payload.text),
                        ),
                      ),
              ),
            ),
          if (isNativeDesktop)
            _field(
              controller: _shortcut,
              label: localized(
                language,
                'Сочетание клавиш',
                'Keyboard shortcut',
              ),
              hint: 'Ctrl+Alt+K',
              enabled: !working,
              issue: invalid,
            ),
          if (notice != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: WorkspaceStatus(label: notice, tone: tone, live: true),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: localized(language, 'Сохранить', 'Save'),
                icon: Icons.save_outlined,
                primary: true,
                busy: pending == 'save',
                onPressed: working || _name.text.trim().isEmpty || invalid
                    ? null
                    : _save,
                hint: 'button-signal-save',
              ),
              if (!firmware)
                CatalogButton(
                  label: localized(language, 'Отправить', 'Send'),
                  icon: Icons.send_outlined,
                  busy: pending == 'send',
                  onPressed: working ? null : _send,
                  hint: 'button-signal-send',
                ),
              if (widget.saved && !preset)
                CatalogButton(
                  label: localized(language, 'Удалить', 'Delete'),
                  icon: Icons.delete_outline,
                  danger: true,
                  busy: pending == 'delete',
                  onPressed: working ? null : () => _delete(language),
                  hint: 'button-signal-delete',
                ),
            ],
          ),
        ],
      ),
    );
    if (widget.embedded) return form;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !working) widget.onClose();
      },
      child: WorkspacePage(
        title: title,
        subtitle: '${input.unitName} / ${input.topic}',
        maxWidth: 840,
        onBack: () {
          if (!working) widget.onClose();
        },
        child: form,
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required bool enabled,
    String? hint,
    bool issue = false,
  }) {
    const border = UnderlineInputBorder(
      borderSide: BorderSide(color: workspaceBorder),
    );
    return Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: controller,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        cursorColor: Theme.of(context).colorScheme.onSurface,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: issue
                ? WorkspaceStatusTone.warning.color
                : workspaceSecondary,
            fontSize: 18,
          ),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          hintText: hint,
          hintStyle: const TextStyle(color: workspaceSecondary),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: border,
          enabledBorder: border,
          focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: workspaceSecondary),
          ),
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
      title: localized(language, 'Удалить сигнал?', 'Delete signal?'),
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
