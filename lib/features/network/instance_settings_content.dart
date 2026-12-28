import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/settings_catalog.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';

class InstanceSettingsContent extends StatefulWidget {
  const InstanceSettingsContent({required this.categoryId, super.key});

  final String categoryId;

  @override
  State<InstanceSettingsContent> createState() =>
      _InstanceSettingsContentState();
}

class _InstanceSettingsContentState extends State<InstanceSettingsContent> {
  final Map<String, String> _drafts = {};
  String? _pending;
  String? _failure;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    if (model.target?.signedIn != true ||
        model.target?.ownsInstance != true ||
        model.targetSettings != null) {
      return;
    }
    await _run('load', model.loadSettings);
  }

  @override
  void didUpdateWidget(InstanceSettingsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryId != widget.categoryId) {
      _saved = false;
      if (_pending != 'load') _failure = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final target = model.target;
    final category = settingCategory(widget.categoryId);
    final values = model.targetSettings;
    final owner = target?.signedIn == true && target?.ownsInstance == true;
    if (!owner || category == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(phrase(language, category.titles), main: true),
        if (_failure case final failure?) _failureNote(language, failure),
        if (_saved)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Semantics(
              liveRegion: true,
              child: WorkspaceStatusText(
                label: localized(
                  language,
                  'Изменения сохранены',
                  'Changes saved',
                ),
                tone: WorkspaceStatusTone.success,
              ),
            ),
          ),
        if (values == null)
          _pending == 'load' || _failure == null
              ? const Center(child: CircularProgressIndicator())
              : Align(
                  alignment: Alignment.centerLeft,
                  child: _button(
                    label: localized(language, 'Повторить', 'Retry'),
                    hint: 'button-setting-retry',
                    onPressed: _load,
                  ),
                )
        else
          _category(category, language, values, showHeading: false),
      ],
    );
  }

  Widget _heading(String label, {bool main = false}) => Padding(
    padding: EdgeInsets.only(bottom: main ? 14 : 9),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: TextStyle(fontSize: main ? 24 : 18, fontWeight: FontWeight.w700),
      ),
    ),
  );

  Widget _category(
    SettingCategory category,
    String language,
    Map<String, Object?> values, {
    bool showHeading = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (showHeading) _heading(phrase(language, category.titles)),
      if (!settingSectionOpen(category, values))
        _note(_lockedText(category, language, values), workspaceSecondary)
      else ...[
        if (category.fields.isNotEmpty) ...[
          _fields(category, language, values),
          const SizedBox(height: 18),
        ],
        for (final id in category.links)
          if (settingCategory(id) case final child?)
            _category(child, language, values),
      ],
    ],
  );

  Widget _failureNote(String language, String failure) => _note(
    describeFailure(failure, language),
    errorColor,
    action: LocalFailure.read(failure) == null
        ? _button(
            label: localized(language, 'Копировать', 'Copy'),
            hint: 'button-copy',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: failure));
            },
          )
        : null,
  );

  Widget _note(String text, Color color, {Widget? action}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: WorkspaceSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: color,
      isError: color == errorColor,
      child: Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(liveRegion: true, child: Text(text)),
          ?action,
        ],
      ),
    ),
  );

  Widget _fields(
    SettingCategory category,
    String language,
    Map<String, Object?> values,
  ) {
    final paired = category.id == 'github';
    final ready = settingFieldsReady(category, values);
    final save = localized(language, 'Сохранить', 'Save');
    final federation = AppScope.of(context).federationApiAvailable;
    final fields = [
      for (final field in category.fields)
        if (field.key == 'pu_instance_retention_days'
            ? !federation
            : category.id == 'instance-flags' &&
                  field.key != 'pu_ff_federation_enable'
            ? federation
            : field.key != instanceNetworkInterfacesSetting ||
                  values.containsKey(field.key))
          field,
    ];
    return WorkspaceSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: workspaceBorder),
            _field(
              fields[i],
              category,
              language,
              values,
              ready: ready,
              paired: paired,
            ),
          ],
          if (paired)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Align(
                alignment: Alignment.centerRight,
                child: _button(
                  label: save,
                  hint: 'button-setting-save',
                  onPressed: _pending == null && _drafts.isNotEmpty
                      ? () => _saveFields(
                          category.fields,
                          values,
                          language,
                          paired: true,
                        )
                      : null,
                  busy: _pending == 'github',
                  primary: true,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _field(
    SettingField field,
    SettingCategory category,
    String language,
    Map<String, Object?> values, {
    required bool ready,
    required bool paired,
  }) {
    final label = field.label(language);
    final current = values[field.key];
    final server = current == null ? '' : '$current';
    final draft = _drafts[field.key];
    final enabled = _pending == null;
    final save = localized(language, 'Сохранить', 'Save');
    final hint = switch (category.id) {
      'resource-limits' || 'rest' => field.key,
      _ =>
        field.kind == 'bool'
            ? 'bool'
            : field.kind == 'enum'
            ? 'enum'
            : 'field',
    };
    final VoidCallback? submit =
        enabled && draft != null && settingIssue(field, draft, language) == null
        ? () => _saveFields(
            paired ? category.fields : [field],
            values,
            language,
            paired: paired,
          )
        : null;
    final Widget input;
    if (field.kind == 'bool') {
      input = Switch(
        value: current == true,
        activeThumbColor: addColor,
        onChanged: enabled && ready
            ? (next) => _patch(field.key, {field.key: next})
            : null,
      );
    } else if (field.kind == 'enum') {
      input = WorkspaceSelect<String>(
        label: label,
        value: field.options.contains(server) ? server : null,
        options: [
          for (final option in field.options)
            WorkspaceSelectOption(option, option),
        ],
        onChanged: enabled
            ? (next) {
                if (next != server) _patch(field.key, {field.key: next});
              }
            : null,
      );
    } else {
      input = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              key: ValueKey(('setting-${field.key}', server)),
              initialValue: draft ?? server,
              enabled: enabled,
              autocorrect: false,
              enableSuggestions: false,
              obscureText:
                  field.key == 'pu_instance_github_token_pat' ||
                  field.key == 'pu_telegram_token',
              decoration: InputDecoration(
                isDense: true,
                isCollapsed: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: workspaceBorder),
                ),
                focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: workspaceSecondary),
                ),
                errorBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: errorColor),
                ),
                focusedErrorBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: errorColor),
                ),
                hintText: field.hint,
                errorText: draft == null
                    ? null
                    : settingIssue(field, draft, language),
                errorMaxLines: 3,
              ),
              onChanged: (value) => setState(() {
                _saved = false;
                if (value.trim() == server.trim()) {
                  _drafts.remove(field.key);
                } else {
                  _drafts[field.key] = value;
                }
              }),
              onFieldSubmitted: (_) => submit?.call(),
            ),
          ),
          if (!paired) ...[
            const SizedBox(width: 8),
            _button(
              label: save,
              hint: 'button-setting-save',
              onPressed: submit,
              busy: _pending == field.key,
            ),
          ],
        ],
      );
    }
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(label, style: const TextStyle(fontSize: 16)),
        ),
        if (field.rangeHint() case final range?)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              range,
              style: const TextStyle(color: workspaceSecondary, fontSize: 13),
            ),
          ),
      ],
    );
    final control = field.kind == 'enum'
        ? input
        : Semantics(
            label: label,
            enabled: enabled && (field.kind != 'bool' || ready),
            child: input,
          );
    return HintTarget(
      id: hint,
      title: label,
      color: hexMuted,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 630;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: wide || field.kind == 'bool'
                ? Row(
                    children: [
                      Expanded(child: caption),
                      const SizedBox(width: 16),
                      if (field.kind == 'bool')
                        control
                      else
                        Expanded(flex: 2, child: control),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [caption, const SizedBox(height: 6), control],
                  ),
          );
        },
      ),
    );
  }

  Widget _button({
    required String label,
    required String hint,
    required VoidCallback? onPressed,
    bool primary = false,
    bool busy = false,
  }) {
    final child = busy
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 6),
              Text(label),
            ],
          )
        : Text(label);
    return HintTarget(
      id: hint,
      title: label,
      color: primary ? addColor : hexMuted,
      child: primary
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: addColor,
                foregroundColor: sceneBackground,
                shape: const BeveledRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
              onPressed: onPressed,
              child: child,
            )
          : TextButton(
              style: TextButton.styleFrom(foregroundColor: workspaceSecondary),
              onPressed: onPressed,
              child: child,
            ),
    );
  }

  Future<void> _saveFields(
    List<SettingField> fields,
    Map<String, Object?> values,
    String language, {
    required bool paired,
  }) async {
    final patch = <String, Object?>{};
    for (final field in fields) {
      final raw = _drafts[field.key] ?? '${values[field.key] ?? ''}';
      if (settingIssue(field, raw, language) != null) return;
      patch[field.key] = parseSetting(field, raw);
    }
    if (paired &&
        patch.values.any((value) => value == '') &&
        patch.values.any((value) => value != '')) {
      setState(
        () => _failure = const LocalFailure(
          'Заполните оба поля GitHub или оставьте оба пустыми.',
          'Fill both GitHub fields or leave both empty.',
        ).toString(),
      );
      return;
    }
    await _patch(paired ? 'github' : fields.single.key, patch);
  }

  Future<void> _patch(String id, Map<String, Object?> values) async {
    final model = AppScope.of(context);
    final ok = await _run(id, () => model.patchSettings(values));
    if (!ok) return;
    setState(() {
      for (final key in values.keys) {
        _drafts.remove(key);
      }
      _saved = true;
    });
  }

  Future<bool> _run(String id, Future<void> Function() action) async {
    if (_pending != null) return false;
    setState(() {
      _pending = id;
      _failure = null;
      _saved = false;
    });
    try {
      await action();
      return mounted;
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
      return false;
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }
}

String _lockedText(
  SettingCategory category,
  String language,
  Map<String, Object?> values,
) {
  final needed = [
    for (final key in category.requires)
      if (values[key] != true) key,
  ].join(', ');
  return localized(
    language,
    'Для этого раздела включите $needed.',
    'Enable $needed to open this section.',
  );
}
