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
  final _error = GlobalKey();
  Unit? _unit;
  String? _failure;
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
          CatalogError(key: _error, language: language, error: failure),
        if (unit != null) ...[
          _nameSection(unit, language, editable),
          _visibilitySection(unit, language, editable),
          _updatesSection(unit, language, editable),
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
              final height = (MediaQuery.textScalerOf(context).scale(23) + 16)
                  .clamp(44.0, double.infinity)
                  .toDouble();
              final name = UnitNameField(
                name: _name,
                enabled: enabled,
                language: language,
                height: height,
                onSave: save,
                onChanged: (_) => setState(() {
                  _failure = null;
                  _saved = null;
                }),
              );
              final button = SizedBox(
                height: height,
                child: CatalogButton(
                  label: localized(language, 'Сохранить имя', 'Save name'),
                  icon: Icons.check,
                  hint: 'unit-name-save',
                  primary: true,
                  fullWidth: true,
                  onPressed: save,
                ),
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

  Widget _visibilitySection(Unit unit, String language, bool enabled) =>
      DetailSection(
        title: localized(language, 'Видимость', 'Visibility'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            UnitVisibilityField(
              visibility: UnitFormFields.visibilityOf(unit),
              language: language,
              onChanged: enabled ? _saveVisibility : null,
              showTitle: false,
            ),
            if (_saved == _UnitSettingsSave.visibility)
              _savedLine(
                localized(
                  language,
                  'Видимость сохранена.',
                  'Visibility saved.',
                ),
              ),
          ],
        ),
      );

  Widget _updatesSection(Unit unit, String language, bool enabled) =>
      DetailSection(
        title: localized(language, 'Обновления', 'Updates'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            UnitReleaseFields(
              repoUuid: unit.repoUuid,
              branches: widget.branches.isEmpty ? _branches : widget.branches,
              fields: _form,
              language: language,
              enabled: enabled,
              onChange: () => setState(() => _saved = null),
            ),
            const Divider(height: 1, color: workspaceBorder),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CatalogButton(
                  label: localized(
                    language,
                    'Сохранить параметры',
                    'Save settings',
                  ),
                  semanticLabel: localized(
                    language,
                    'Сохранить параметры обновления',
                    'Save update settings',
                  ),
                  icon: Icons.check,
                  hint: 'save',
                  primary: true,
                  onPressed: enabled && _form.hasUpdateChanges(unit)
                      ? _saveUpdates
                      : null,
                ),
                if (_saved == _UnitSettingsSave.updates)
                  WorkspaceStatus(
                    label: localized(
                      language,
                      'Параметры обновления сохранены.',
                      'Update settings saved.',
                    ),
                    tone: WorkspaceStatusTone.success,
                    live: true,
                  ),
              ],
            ),
          ],
        ),
      );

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
      _showFailure(issue);
      return;
    }
    await _save({'name': name}, _UnitSettingsSave.name);
  }

  Future<void> _saveVisibility(String visibility) async {
    final unit = _unit;
    if (unit == null || visibility == UnitFormFields.visibilityOf(unit)) return;
    await _save({'visibility_level': visibility}, _UnitSettingsSave.visibility);
  }

  Future<void> _saveUpdates() async {
    final unit = _unit;
    if (unit == null || !_ready) return;
    final language = AppScope.of(context).vault.language;
    final problem = _form.updateProblem(language);
    if (problem != null) {
      _showFailure(problem);
      return;
    }
    final patch = _form.updateBody();
    if (_form.tagUuid == unit.targetTagUuid &&
        _form.branch == unit.branch &&
        unit.selectedTagUuid != null) {
      patch.remove('repository_tag_uuid');
    }
    await _save(
      patch,
      _UnitSettingsSave.updates,
      previewNeeded: _form.needsManualPreview(unit),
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
    final keepUpdates =
        action != _UnitSettingsSave.updates && _form.hasUpdateChanges(previous);
    final keepName =
        action != _UnitSettingsSave.name && _name.text.trim() != previous.name;
    setState(() {
      _busy = true;
      _saved = null;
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
        if (!keepUpdates) _form.takeUpdates(unit);
        _saved = action;
      });
      widget.onSaved?.call(unit);
    } catch (error) {
      if (current()) _showFailure('$error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _confirming = false;
        });
      }
    }
  }

  void _showFailure(String error) {
    setState(() => _failure = error);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_error.currentContext case final context?) {
        Scrollable.ensureVisible(context);
      }
    });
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

enum _UnitSettingsSave { name, visibility, updates }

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
