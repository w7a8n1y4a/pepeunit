import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../desktop/desktop_channel.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../locale/time_zones.dart';
import '../../units/unit_signal.dart';
import '../workspace/workspace_page.dart';

InputDecoration profileInputDecoration(BuildContext context, {String? hint}) {
  final normal = BeveledRectangleBorder(
    borderRadius: BorderRadius.circular(5),
    side: const BorderSide(color: workspaceBorder),
  );
  final shape = _ProfileInputBorder(normal);
  return InputDecoration(
    isCollapsed: false,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    hintText: hint,
    border: shape,
    enabledBorder: shape,
    disabledBorder: shape,
    focusedBorder: shape.copyWith(
      borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class _ProfileInputBorder extends InputBorder {
  _ProfileInputBorder(this.shape) : super(borderSide: shape.side);

  final BeveledRectangleBorder shape;

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => shape.dimensions;

  @override
  InputBorder copyWith({BorderSide? borderSide}) =>
      _ProfileInputBorder(shape.copyWith(side: borderSide));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getInnerPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getOuterPath(rect, textDirection: textDirection);

  @override
  InputBorder scale(double t) => _ProfileInputBorder(
    shape.copyWith(
      side: shape.side.scale(t),
      borderRadius: shape.borderRadius * t,
    ),
  );

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) => shape.paint(canvas, rect, textDirection: textDirection);
}

class ProfileNotifications extends StatelessWidget {
  const ProfileNotifications({this.enabled = true, super.key});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final prefs = model.vault.alerts;
    final hoursAndMinutes = prefs.time.split(':');
    final hour = int.tryParse(hoursAndMinutes.first) ?? 16;
    final minute = int.tryParse(hoursAndMinutes.last) ?? 0;
    final time = localized(language, 'Время UTC', 'UTC time');
    return _PreferencePanel(
      title: localized(language, 'Уведомления', 'Notifications'),
      children: [
        _switch(
          language,
          'profile-summaries',
          'Ежедневные сводки',
          'Daily summaries',
          prefs.scheduled,
          enabled ? model.setScheduledAlerts : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 0, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  time,
                  style: const TextStyle(color: workspaceSecondary),
                ),
              ),
              SizedBox(
                width: 72,
                child: _select<int>(
                  hint: 'profile-time',
                  label: localized(language, 'Часы UTC', 'UTC hour'),
                  value: hour,
                  items: [for (var i = 0; i < 24; i++) (i, _digits(i))],
                  onChanged: enabled
                      ? (value) => model.setAlertTime(
                          '${_digits(value)}:${_digits(minute)}',
                        )
                      : null,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(':'),
              ),
              SizedBox(
                width: 72,
                child: _select<int>(
                  hint: 'profile-time',
                  label: localized(language, 'Минуты UTC', 'UTC minute'),
                  value: minute,
                  items: [for (var i = 0; i < 60; i++) (i, _digits(i))],
                  onChanged: enabled
                      ? (value) => model.setAlertTime(
                          '${_digits(hour)}:${_digits(value)}',
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: workspaceBorder),
        _switch(
          language,
          'profile-data-pipe',
          'DataPipe',
          'DataPipe',
          prefs.dataPipe,
          enabled ? model.setDataPipeAlerts : null,
        ),
        const Divider(height: 1, color: workspaceBorder),
        _switch(
          language,
          'profile-telegram',
          'Дублировать в Telegram',
          'Send a copy to Telegram',
          prefs.telegram,
          enabled ? model.setTelegramAlerts : null,
        ),
      ],
    );
  }

  String _digits(int value) => value.toString().padLeft(2, '0');

  Widget _switch(
    String language,
    String hint,
    String ru,
    String en,
    bool value,
    ValueChanged<bool>? onChanged,
  ) {
    final title = localized(language, ru, en);
    return HintTarget(
      id: hint,
      title: title,
      color: workspaceSecondary,
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 2),
        title: Text(title),
        value: value,
        activeThumbColor: addColor,
        activeTrackColor: addColor.withValues(alpha: 0.28),
        onChanged: onChanged,
      ),
    );
  }
}

class ProfileApplication extends StatelessWidget {
  const ProfileApplication({super.key});

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final zone = zoneMinutes(model.vault.timeZone);
    final languageTitle = localized(
      language,
      'Язык интерфейса',
      'Interface language',
    );
    final timeTitle = localized(language, 'Часовой пояс', 'Time zone');
    return _PreferencePanel(
      title: localized(language, 'Приложение', 'Application'),
      children: [
        Text(languageTitle),
        _select(
          hint: 'profile-language',
          label: languageTitle,
          value: language,
          items: [
            for (final item in appLanguages) (item.code, item.nativeName),
          ],
          onChanged: model.setLanguage,
        ),
        const SizedBox(height: 4),
        Text(timeTitle),
        _select<int>(
          hint: 'profile-time-zone',
          label: timeTitle,
          value: zone,
          items: [
            if (!timeZones.any((option) => option.minutes == zone))
              (zone, 'UTC ${formatUtcOffset(zone)}'),
            for (final option in timeZones)
              (option.minutes, option.label(language)),
          ],
          onChanged: model.setTimeZone,
        ),
        if (isNativeDesktop) ...[
          const SizedBox(height: 4),
          const _ShortcutEditor(),
        ],
      ],
    );
  }
}

class _PreferencePanel extends StatelessWidget {
  const _PreferencePanel({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => WorkspaceSurface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        ...children,
      ],
    ),
  );
}

Widget _select<T extends Object>({
  required String hint,
  required String label,
  required T value,
  required List<(T, String)> items,
  required ValueChanged<T>? onChanged,
}) => HintTarget(
  id: hint,
  title: label,
  color: workspaceSecondary,
  child: WorkspaceSurface(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    opacity: 0.55,
    child: Semantics(
      label: label,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          isExpanded: true,
          borderRadius: const BorderRadius.all(Radius.circular(5)),
          menuMaxHeight: 340,
          iconSize: 18,
          value: value,
          items: [
            for (final (value, text) in items)
              DropdownMenuItem(
                value: value,
                child: Text(text, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: onChanged == null
              ? null
              : (value) {
                  if (value != null) onChanged(value);
                },
        ),
      ),
    ),
  ),
);

class _ShortcutEditor extends StatefulWidget {
  const _ShortcutEditor();

  @override
  State<_ShortcutEditor> createState() => _ShortcutEditorState();
}

class _ShortcutEditorState extends State<_ShortcutEditor> {
  late final _shortcut = TextEditingController(
    text: AppScope.of(context).vault.controlShortcut ?? '',
  );
  String? _failure;
  bool _saving = false;

  @override
  void dispose() {
    _shortcut.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final title = localized(
      language,
      'Сочетание для открытия аппаратов',
      'Shortcut to open Units',
    );
    final raw = _shortcut.text.trim();
    final normalized = normalizeShortcut(raw);
    final valid = raw.isEmpty || normalized != null;
    final changed =
        valid && (normalized ?? '') != (model.vault.controlShortcut ?? '');
    final registered = !model.failedDesktopShortcuts.contains(
      model.controlShortcutId,
    );
    final save = localized(language, 'Сохранить сочетание', 'Save shortcut');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(title),
        HintTarget(
          id: 'profile-shortcut',
          title: title,
          color: workspaceSecondary,
          child: TextField(
            controller: _shortcut,
            enabled: !_saving,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() => _failure = null),
            onSubmitted: (_) {
              if (changed && !_saving) _save();
            },
            decoration: profileInputDecoration(context, hint: 'Ctrl+Alt+K'),
          ),
        ),
        if (!valid)
          Text(
            localized(language, 'Проверьте сочетание.', 'Check the shortcut.'),
            style: const TextStyle(color: errorColor),
          )
        else if (_failure case final failure?)
          Text(
            describeFailure(failure, language),
            style: const TextStyle(color: errorColor),
          )
        else if (!changed && !registered)
          Text(
            localized(
              language,
              'Недоступно в системе.',
              'Unavailable in the system.',
            ),
            style: const TextStyle(color: errorColor),
          ),
        HintTarget(
          id: 'save',
          title: save,
          color: addColor,
          child: TextButton(
            onPressed: changed && !_saving ? _save : null,
            style: TextButton.styleFrom(foregroundColor: addColor),
            child: Text(save),
          ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final model = AppScope.of(context);
    setState(() => _saving = true);
    try {
      await model.setControlShortcut(_shortcut.text);
      if (mounted) _shortcut.text = model.vault.controlShortcut ?? '';
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
