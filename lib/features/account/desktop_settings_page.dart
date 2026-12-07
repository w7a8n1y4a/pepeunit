import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../desktop/desktop_channel.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/sections.dart';
import '../../units/unit_signal.dart';
import '../hex_page.dart';
import '../line_input.dart';

class DesktopSettingsPage extends StatefulWidget {
  const DesktopSettingsPage({super.key});

  @override
  State<DesktopSettingsPage> createState() => _DesktopSettingsPageState();
}

class _DesktopSettingsPageState extends State<DesktopSettingsPage> {
  TextEditingController? _shortcut;
  String? _failure;
  bool _open = false;
  bool _saving = false;

  @override
  void dispose() {
    _shortcut?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String label(String ru, String en) => localized(language, ru, en);
    final saved = model.vault.controlShortcut ?? '';
    final shortcut = _shortcut ??= TextEditingController(text: saved);
    final raw = shortcut.text.trim();
    final normalized = normalizeShortcut(raw);
    final valid = raw.isEmpty || normalized != null;
    final changed = valid && (normalized ?? '') != saved;
    final unavailable =
        !changed &&
        model.failedDesktopShortcuts.contains(model.controlShortcutId);
    final wide = hexWide(MediaQuery.sizeOf(context));
    final slots = [
      for (final slot in cardBoard(['hotkey', 'save', 'quit'], wide: wide))
        switch (slot.id) {
          'back' => backSlot(language, q: slot.q, r: slot.r),
          'hotkey' => HexSlot(
            id: 'hotkey',
            title: label('Открыть управление', 'Open control'),
            color: peopleColor,
            q: slot.q,
            r: slot.r,
            body: FractionallySizedBox(
              widthFactor: 0.72,
              child: LineInput(
                color: peopleColor,
                controller: shortcut,
                hint: 'Ctrl+Alt+K',
                issue: !valid
                    ? label('Проверьте сочетание', 'Check the shortcut')
                    : unavailable
                    ? label('Недоступно в системе', 'Unavailable in the system')
                    : null,
                onChanged: (_) => setState(() {
                  _failure = null;
                  _open = false;
                }),
                onSubmitted: (_) {
                  if (changed) _save();
                },
              ),
            ),
          ),
          'save' => HexSlot(
            id: 'save',
            title: label('Сохранить', 'Save'),
            color: changed || _saving ? addColor : hexMuted,
            q: slot.q,
            r: slot.r,
            icon: 'assets/icons/actions/check.svg',
            enabled: changed && !_saving,
            busy: _saving,
          ),
          _ => HexSlot(
            id: 'quit',
            title: label('Выйти из клиента', 'Quit client'),
            color: peopleColor,
            q: slot.q,
            r: slot.r,
            icon: 'assets/icons/actions/power.svg',
          ),
        },
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(
      slots: slots,
      onTap: (id) async {
        switch (id) {
          case 'back':
            popOrHome(context);
          case 'error':
            setState(() => _open = true);
          case 'save':
            await _save();
          case 'quit':
            try {
              await quitDesktop();
            } catch (error) {
              if (mounted) setState(() => _failure = '$error');
            }
        }
      },
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final model = AppScope.of(context);
    final shortcut = _shortcut!;
    setState(() {
      _saving = true;
      _failure = null;
      _open = false;
    });
    try {
      await model.setControlShortcut(shortcut.text);
      if (mounted) shortcut.text = model.vault.controlShortcut ?? '';
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
