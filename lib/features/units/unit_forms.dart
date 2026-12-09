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
  var _saved = false;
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
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (_loading || _busy) const LinearProgressIndicator(minHeight: 2),
        if (_failure case final failure?)
          CatalogError(language: language, error: failure),
        if (unit != null) ...[
          UnitIdentityFields(
            name: _name,
            fields: _form,
            enabled: _ready,
            language: language,
            issue: _issue,
            onVisibility: (value) => setState(() => _form.visibility = value),
          ),
          UnitReleaseFields(
            repoUuid: unit.repoUuid,
            branches: widget.branches.isEmpty ? _branches : widget.branches,
            fields: _form,
            language: language,
            enabled: _ready,
            onChange: () => setState(() {}),
          ),
          if (!widget.embedded)
            UnitAvatar(
              unit: unit,
              editable: unitOwnedBy(unit.creatorUuid, model.target?.userUuid),
              enabled: _ready,
              onSaved: (updated) => setState(() => _unit = updated),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CatalogButton(
              label: localized(language, 'Сохранить', 'Save'),
              icon: Icons.check,
              hint: 'save',
              primary: true,
              onPressed: _ready ? _save : null,
            ),
          ),
          if (_saved)
            Semantics(
              liveRegion: true,
              child: Text(
                localized(language, 'Изменения сохранены.', 'Changes saved.'),
              ),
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

  Future<void> _save() async {
    if (!_ready) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final targetUrl = model.target?.url;
    final token = model.target?.token;
    final name = _name.text.trim();
    final problem = _form.problem(language, name);
    if (problem != null) {
      setState(() {
        _issue = problem.issue;
        _failure = problem.failure;
      });
      return;
    }
    final patch = _form.body(name);
    if (_form.tagUuid == _unit!.targetTagUuid &&
        _unit!.selectedTagUuid != null) {
      patch.remove('repository_tag_uuid');
    }
    final previewNeeded = _form.needsManualPreview(_unit!);
    setState(() {
      _busy = true;
      _saved = false;
      _issue = null;
      _failure = null;
    });
    try {
      if (previewNeeded) {
        final preview = await model.checkManualUpdate(widget.uuid, patch);
        if (!mounted) return;
        if (preview.warnings.isNotEmpty) {
          setState(() {
            _busy = false;
            _confirming = true;
          });
          final confirmed = await _confirmUpdate(preview, language);
          if (!confirmed || !mounted) return;
          setState(() {
            _busy = true;
            _confirming = false;
          });
        }
        if (model.target?.url != targetUrl || model.target?.token != token) {
          return;
        }
      }
      final unit = await model.updateUnit(widget.uuid, patch);
      if (!mounted) return;
      if (_name.text != unit.name) _name.text = unit.name;
      setState(() {
        _unit = unit;
        _form.takeUnit(unit);
        _saved = true;
      });
      widget.onSaved?.call(unit);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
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
