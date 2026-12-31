import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/github_token.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/settings_catalog.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../billing/owner.dart';
import '../secret_visibility.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import '../workspace/workspace_switch.dart';

class InstanceSettingsContent extends StatefulWidget {
  const InstanceSettingsContent({
    required this.categoryId,
    this.onCalibration,
    super.key,
  });

  final String categoryId;
  final VoidCallback? onCalibration;

  @override
  State<InstanceSettingsContent> createState() =>
      _InstanceSettingsContentState();
}

class _InstanceSettingsContentState extends State<InstanceSettingsContent> {
  static const _githubPat = 'pu_instance_github_token_pat';
  final Map<String, String> _drafts = {};
  Map<String, Object?>? _settings;
  Future<GitHubTokenInfo>? _githubCheck;
  GitHubTokenInfo? _verified;
  LocalFailure? _githubFailure;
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = AppScope.of(context).targetSettings;
    if (!identical(_settings, settings)) {
      _settings = settings;
      _clearGitHubCheck();
    }
  }

  @override
  void didUpdateWidget(InstanceSettingsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryId != widget.categoryId) {
      _clearGitHubCheck();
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
    final values = _settings;
    final owner = target?.signedIn == true && target?.ownsInstance == true;
    if (!owner || category == null) return const SizedBox.shrink();
    if (category.id == 'resource-limits' &&
        values != null &&
        values.containsKey('pu_ff_billing_enable')) {
      return OwnerBilling(
        key: ValueKey((target?.url, target?.userUuid)),
        settings: values,
        onCalibration: model.dataPipeEnabled ? widget.onCalibration : null,
      );
    }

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
      child: Text(label, style: TextStyle(fontSize: main ? 24 : 18)),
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
            if (settingSectionOpen(child, values))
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
    final federation = AppScope.of(context).federationApiAvailable;
    final fields = category.fields
        .where(
          (field) => switch (field.key) {
            'pu_notification_data_pipe_alert_batch' =>
              values['pu_ff_datapipe_enable'] != false,
            'pu_instance_retention_days' => !federation,
            instanceNetworkInterfacesSetting => values.containsKey(field.key),
            registrationFlag => values[field.key] is bool,
            'pu_ff_federation_enable' => true,
            _ when category.id == 'instance-flags' =>
              federation && values['pu_ff_federation_enable'] != false,
            _ => true,
          },
        )
        .toList();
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
          if (paired) _githubActions(category, language, values),
        ],
      ),
    );
  }

  void _clearGitHubCheck() {
    _githubCheck = null;
    _verified = null;
    _githubFailure = null;
  }

  Future<void> _verifyGitHub(String token) async {
    final request = AppScope.of(context).verifyGitHubToken(token);
    setState(() {
      _clearGitHubCheck();
      _githubCheck = request;
      _failure = null;
      _saved = false;
    });
    try {
      final result = await request;
      if (mounted && _githubCheck == request) {
        setState(() {
          _githubCheck = null;
          _verified = result;
        });
      }
    } on LocalFailure catch (failure) {
      if (mounted && _githubCheck == request) {
        setState(() {
          _githubCheck = null;
          _githubFailure = failure;
        });
      }
    }
  }

  Widget _githubActions(
    SettingCategory category,
    String language,
    Map<String, Object?> values,
  ) {
    final token = (_drafts[_githubPat] ?? '${values[_githubPat] ?? ''}').trim();
    final changed = category.fields.any(
      (field) => _drafts.containsKey(field.key),
    );
    final busy = _githubCheck != null;
    final enabled = _pending == null && !busy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              _button(
                label: localized(language, 'Проверить токен', 'Check token'),
                hint: 'button-check-github-token',
                busy: busy,
                onPressed: enabled && token.isNotEmpty
                    ? () => _verifyGitHub(token)
                    : null,
              ),
              _button(
                label: localized(language, 'Сохранить', 'Save'),
                hint: 'button-setting-save',
                onPressed: enabled && changed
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
            ],
          ),
          if (_verified case final info?)
            Semantics(
              liveRegion: true,
              child: Text(
                _verifiedToken(language, info),
                style: const TextStyle(color: addColor),
              ),
            ),
          if (_githubFailure case final failure?)
            Semantics(
              liveRegion: true,
              child: Text(
                localized(language, failure.ru, failure.en),
                style: const TextStyle(color: errorColor),
              ),
            ),
        ],
      ),
    );
  }

  String _verifiedToken(String language, GitHubTokenInfo info) {
    final valid = localized(language, 'Токен действителен', 'Token is valid');
    final account = '$valid · @${info.login}';
    if (info.remaining == null || info.limit == null) return account;
    return localized(
      language,
      '$account · Осталось ${info.remaining} из ${info.limit} запросов',
      '$account · ${info.remaining} of ${info.limit} requests remaining',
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
    final server = field.inputText(current);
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
        enabled && draft != null && field.inputIssue(draft, language) == null
        ? () => _saveFields(
            paired ? category.fields : [field],
            values,
            language,
            paired: paired,
          )
        : null;
    final Widget input;
    if (field.kind == 'bool') {
      input = WorkspaceSwitch(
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
      final secret =
          field.key == _githubPat || field.key == 'pu_telegram_token';
      Widget editor(bool hidden, Widget? toggle) => TextFormField(
        key: secret
            ? ValueKey('setting-${field.key}')
            : ValueKey(('setting-${field.key}', '${current ?? ''}')),
        initialValue: draft ?? server,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: !secret,
        obscureText: hidden,
        decoration: InputDecoration(
          suffixIcon: toggle,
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
          errorText: draft == null ? null : field.inputIssue(draft, language),
          errorMaxLines: 3,
        ),
        onChanged: (value) => setState(() {
          if (paired) _clearGitHubCheck();
          _saved = false;
          if (value.trim() == server.trim() ||
              (field.key == instanceNetworkInterfacesSetting &&
                  field.parseInput(value) == current)) {
            _drafts.remove(field.key);
          } else {
            _drafts[field.key] = value;
          }
        }),
        onFieldSubmitted: (_) => submit?.call(),
      );
      input = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: secret
                ? SecretVisibility(
                    key: ValueKey((field.key, ObjectKey(values))),
                    enabled: enabled,
                    builder: editor,
                  )
                : editor(false, null),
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
        if (field.inputHelp(language) case final range?)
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
      final raw = _drafts[field.key] ?? field.inputText(values[field.key]);
      if (field.inputIssue(raw, language) != null) return;
      patch[field.key] = field.parseInput(raw);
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
      _clearGitHubCheck();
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
