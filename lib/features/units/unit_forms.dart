import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../account/icon_file.dart';
import '../../app_scope.dart';
import '../../locale/failure.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../code/code_modal.dart';
import '../workspace/avatar_editor.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'unit_editor_fields.dart';
import 'unit_form_parts.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

class UnitSettingsPage extends StatefulWidget {
  const UnitSettingsPage({
    required this.uuid,
    this.embedded = false,
    this.initialUnit,
    this.branches = const [],
    this.onSaved,
    super.key,
  });

  final String uuid;
  final bool embedded;
  final Unit? initialUnit;
  final List<String> branches;
  final ValueChanged<Unit>? onSaved;

  @override
  State<UnitSettingsPage> createState() => _UnitSettingsPageState();
}

class _UnitSettingsPageState extends State<UnitSettingsPage> {
  final _name = TextEditingController();
  final _form = UnitFormFields();
  Unit? _unit;
  String? _failure;
  String? _issue;
  var _loading = true;
  var _busy = false;
  var _confirming = false;
  _UnitSettingsSave? _saved;
  List<String> _branches = const [];

  bool get _ready => _unit != null && !_loading && !_busy && !_confirming;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialUnit;
    if (initial != null) {
      _name.text = initial.name;
      _unit = initial;
      _form.takeUnit(initial);
      _loading = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (initial == null) {
        _load();
      } else if (widget.branches.isEmpty) {
        _readBranches(initial.repoUuid);
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final title = localized(language, 'Настройки аппарата', 'Unit settings');
    final unit = _unit;
    final editable =
        _ready &&
        unit != null &&
        unitOwnedBy(unit.creatorUuid, model.target?.userUuid);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (_loading || _busy) const LinearProgressIndicator(minHeight: 2),
        if (_failure case final failure?)
          CatalogError(language: language, error: failure),
        if (unit != null) ...[
          _nameSection(unit, language, editable),
          _settingsSection(unit, language, editable),
          if (!widget.embedded)
            UnitAvatar(
              unit: unit,
              editable: unitOwnedBy(unit.creatorUuid, model.target?.userUuid),
              enabled: _ready,
              onSaved: (updated) => setState(() => _unit = updated),
            ),
        ],
      ],
    );
    if (widget.embedded) return content;
    return WorkspacePage(
      title: title,
      onBack: () => popOrHome(context),
      maxWidth: 760,
      child: content,
    );
  }

  Widget _nameSection(Unit unit, String language, bool enabled) {
    final save = enabled && _name.text.trim() != unit.name ? _saveName : null;
    return DetailSection(
      title: localized(language, 'Имя аппарата', 'Unit name'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final name = UnitNameField(
                name: _name,
                enabled: enabled,
                language: language,
                issue: _issue,
                onSave: save,
                onChanged: (_) => setState(() {
                  _issue = null;
                  _saved = null;
                }),
              );
              final button = CatalogButton(
                label: localized(language, 'Сохранить имя', 'Save name'),
                icon: Icons.check,
                hint: 'unit-name-save',
                primary: true,
                onPressed: save,
              );
              if (constraints.maxWidth < 430) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [name, button],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Expanded(child: name),
                  button,
                ],
              );
            },
          ),
          if (_saved == _UnitSettingsSave.name)
            _savedLine(localized(language, 'Имя сохранено.', 'Name saved.')),
        ],
      ),
    );
  }

  Widget _settingsSection(Unit unit, String language, bool enabled) {
    final dirty =
        _form.visibility != UnitFormFields.visibilityOf(unit) ||
        _form.hasUpdateChanges(unit);
    return DetailSection(
      title: localized(language, 'Настройки', 'Settings'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          UnitVisibilityField(
            visibility: _form.visibility,
            language: language,
            onChanged: enabled
                ? (value) => setState(() {
                    _form.visibility = value;
                    _saved = null;
                  })
                : null,
          ),
          const Divider(height: 1, color: workspaceBorder),
          Text(
            localized(language, 'Обновления', 'Updates'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          UnitReleaseFields(
            repoUuid: unit.repoUuid,
            branches: widget.branches.isEmpty ? _branches : widget.branches,
            fields: _form,
            language: language,
            enabled: enabled,
            onChange: () => setState(() => _saved = null),
          ),
          CatalogButton(
            label: localized(language, 'Сохранить настройки', 'Save settings'),
            icon: Icons.check,
            hint: 'save',
            primary: true,
            onPressed: enabled && dirty ? _saveSettings : null,
          ),
          if (_saved == _UnitSettingsSave.settings)
            _savedLine(
              localized(language, 'Настройки сохранены.', 'Settings saved.'),
            ),
        ],
      ),
    );
  }

  Widget _savedLine(String text) =>
      Semantics(liveRegion: true, child: Text(text));

  Future<void> _readBranches(String uuid) async {
    if (uuid.isEmpty) return;
    try {
      final repo = await AppScope.of(context).readRepo(uuid);
      if (mounted && _unit?.repoUuid == uuid) {
        setState(() => _branches = repo.branches);
      }
    } catch (_) {
      // The selected branch remains usable with the unit's own data.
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
      final unit = await model.readUnit(widget.uuid);
      if (!mounted) return;
      if (!unitOwnedBy(unit.creatorUuid, model.target?.userUuid)) {
        throw const LocalFailure(
          'Изменять аппарат может его создатель.',
          'Only the unit creator can edit it.',
        );
      }
      _name.text = unit.name;
      setState(() {
        _unit = unit;
        _form.takeUnit(unit);
        _loading = false;
      });
      if (widget.branches.isEmpty) await _readBranches(unit.repoUuid);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  Future<void> _saveName() async {
    final model = AppScope.of(context);
    final name = _name.text.trim();
    final issue = UnitFormFields.nameIssue(model.vault.language, name);
    if (issue != null) {
      setState(() {
        _issue = issue;
        _failure = null;
      });
      return;
    }
    await _save({'name': name}, _UnitSettingsSave.name);
  }

  Future<void> _saveSettings() async {
    final unit = _unit;
    if (unit == null || !_ready) return;
    final updatesChanged = _form.hasUpdateChanges(unit);
    final language = AppScope.of(context).vault.language;
    final problem = updatesChanged ? _form.updateProblem(language) : null;
    if (problem != null) {
      setState(() => _failure = problem);
      return;
    }
    final patch = {
      if (_form.visibility != UnitFormFields.visibilityOf(unit))
        'visibility_level': _form.visibility,
      if (updatesChanged) ..._form.updateBody(),
    };
    if (_form.tagUuid == unit.targetTagUuid &&
        _form.branch == unit.branch &&
        unit.selectedTagUuid != null) {
      patch.remove('repository_tag_uuid');
    }
    await _save(
      patch,
      _UnitSettingsSave.settings,
      previewNeeded: updatesChanged && _form.needsManualPreview(unit),
    );
  }

  Future<void> _save(
    Map<String, Object?> patch,
    _UnitSettingsSave action, {
    bool previewNeeded = false,
  }) async {
    final previous = _unit;
    if (!_ready || previous == null || patch.isEmpty) return;
    final model = AppScope.of(context);
    if (!unitOwnedBy(previous.creatorUuid, model.target?.userUuid)) return;
    final language = model.vault.language;
    final uuid = widget.uuid;
    final session = (model.target?.url, model.target?.token);
    bool current() =>
        mounted &&
        widget.uuid == uuid &&
        session == (model.target?.url, model.target?.token);
    final keepVisibility =
        action == _UnitSettingsSave.name &&
        _form.visibility != UnitFormFields.visibilityOf(previous);
    final keepUpdates =
        action == _UnitSettingsSave.name && _form.hasUpdateChanges(previous);
    final keepName =
        action == _UnitSettingsSave.settings &&
        _name.text.trim() != previous.name;
    setState(() {
      _busy = true;
      _saved = null;
      if (action == _UnitSettingsSave.name) _issue = null;
      _failure = null;
    });
    try {
      if (previewNeeded) {
        final preview = await model.checkManualUpdate(uuid, patch);
        if (!current()) return;
        if (preview.warnings.isNotEmpty) {
          setState(() {
            _busy = false;
            _confirming = true;
          });
          final confirmed = await _confirmUpdate(preview, language);
          if (!confirmed || !current()) return;
          setState(() {
            _busy = true;
            _confirming = false;
          });
        }
      }
      final unit = await model.updateUnit(uuid, patch);
      if (!current()) return;
      if (!keepName && _name.text != unit.name) _name.text = unit.name;
      setState(() {
        _unit = unit;
        if (!keepVisibility) {
          _form.visibility = UnitFormFields.visibilityOf(unit);
        }
        if (!keepUpdates) _form.takeUpdates(unit);
        _saved = action;
      });
      widget.onSaved?.call(unit);
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _confirming = false;
        });
      }
    }
  }

  Future<bool> _confirmUpdate(UnitUpdatePreview preview, String language) {
    final selected = localized(language, 'Выбрано', 'Selected');
    final target = localized(language, 'Будет выбрано', 'Will be selected');
    final text = [
      '$selected ${preview.selectedTag ?? '—'}',
      '$target ${preview.targetTag}',
      '',
      for (final warning in preview.warnings) _warningText(language, warning),
    ].join('\n');
    return showCodeText(
      context,
      title: localized(language, 'Изменения контракта', 'Contract changes'),
      color: unitsColor,
      text: text,
      confirmLabel: localized(language, 'Сохранить', 'Save'),
    );
  }

  String _warningText(String language, UnitSchemaWarning warning) {
    final action = switch (warning.kind) {
      'added' => localized(language, 'Добавлено', 'Added'),
      'removed' => localized(language, 'Удалено', 'Removed'),
      'type_changed' => localized(language, 'Изменён тип', 'Type changed'),
      _ => localized(language, 'Изменено', 'Changed'),
    };
    final path = warning.path.isEmpty ? r'$' : warning.path.join('.');
    final before = warning.beforeType;
    final after = warning.afterType;
    final types = before != null && after != null ? ' ($before → $after)' : '';
    return '$action $path$types';
  }
}

enum _UnitSettingsSave { name, settings }

class UnitAvatar extends StatefulWidget {
  const UnitAvatar({
    required this.unit,
    required this.editable,
    required this.onSaved,
    this.enabled = true,
    super.key,
  });

  final Unit unit;
  final bool editable;
  final bool enabled;
  final ValueChanged<Unit> onSaved;

  @override
  State<UnitAvatar> createState() => _UnitAvatarState();
}

class _UnitAvatarState extends State<UnitAvatar> {
  var _uploading = false;
  String? _failure;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final enabled = widget.editable && widget.enabled && !_uploading;
    return Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AvatarEditor(
          image: model.cachedIcon(widget.unit.iconUuid),
          icon: 'assets/icons/sections/micro.svg',
          language: language,
          hint: 'avatar',
          editable: widget.editable,
          busy: _uploading,
          onPick: enabled
              ? () => _upload(
                  () => model.files.pick(
                    dialogTitle: localized(language, 'Аватар', 'Avatar'),
                  ),
                )
              : null,
          onDrop: enabled ? _upload : null,
        ),
        if (_failure case final failure?)
          CatalogError(language: language, error: failure),
      ],
    );
  }

  Future<void> _upload(Future<Uint8List?> Function() getBytes) async {
    if (_uploading || !widget.editable || !widget.enabled) return;
    final model = AppScope.of(context);
    final uuid = widget.unit.uuid;
    final session = (model.target?.url, model.target?.token);
    bool current() =>
        mounted &&
        widget.unit.uuid == uuid &&
        session == (model.target?.url, model.target?.token);
    setState(() {
      _uploading = true;
      _failure = null;
    });
    try {
      final bytes = await getBytes();
      if (bytes == null || !current() || !widget.editable) return;
      final problem = iconProblem(bytes);
      if (problem != null) {
        throw LocalFailure(
          iconProblemText(problem, 'ru') ?? problem,
          iconProblemText(problem, 'en') ?? problem,
        );
      }
      await model.uploadEntityIcon(uuid, 'Unit', bytes);
      if (!current()) return;
      final updated = await model.readUnit(uuid);
      if (current()) widget.onSaved(updated);
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }
}
