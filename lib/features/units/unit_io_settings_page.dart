import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_switch.dart';
import 'units_chrome.dart';

class UnitIoSettingsPage extends StatefulWidget {
  const UnitIoSettingsPage({
    required this.uuid,
    this.initialIo,
    this.onSaved,
    this.onSaving,
    super.key,
  });

  final String uuid;
  final UnitIo? initialIo;
  final ValueChanged<UnitIo>? onSaved;
  final ValueChanged<bool>? onSaving;

  @override
  State<UnitIoSettingsPage> createState() => _UnitIoSettingsPageState();
}

class _UnitIoSettingsPageState extends State<UnitIoSettingsPage> {
  UnitIo? _io;
  String? _pendingVisibility;
  bool? _pendingRewrite;
  String? _failure;
  bool _loading = true;

  bool get _busy => _pendingVisibility != null || _pendingRewrite != null;

  @override
  void initState() {
    super.initState();
    _io = widget.initialIo;
    _loading = _io == null;
    if (_loading) _loadAfterLayout();
  }

  @override
  void didUpdateWidget(UnitIoSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid != oldWidget.uuid) {
      _io = widget.initialIo;
      _loading = _io == null;
      _pendingVisibility = null;
      _pendingRewrite = null;
      _failure = null;
      if (_loading) _loadAfterLayout();
    } else if (!_busy && widget.initialIo != oldWidget.initialIo) {
      _io = widget.initialIo;
    }
  }

  void _loadAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final io = _io;
    final visibility = localized(language, 'Видимость', 'Visibility');
    final rewrite = localized(
      language,
      'Разрешить перезапись входа',
      'Allow overwriting the input',
    );
    final canEdit =
        io != null &&
        model.signedIn &&
        (io.creatorUuid.isEmpty && !model.federationApiAvailable ||
            unitOwnedBy(io.creatorUuid, model.target?.userUuid));
    final title = localized(language, 'Настройки топика', 'Topic settings');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (widget.initialIo != null)
          Text(title, style: Theme.of(context).textTheme.titleLarge),
        if (_failure case final failure?)
          CatalogError(
            language: language,
            error: failure,
            retry: io == null ? _load : null,
          ),
        if (_loading || _busy) const LinearProgressIndicator(minHeight: 2),
        if (io != null) ...[
          if (!model.federationApiAvailable)
            DetailSection(
              title: visibility,
              child: HintTarget(
                id: 'node-visibility',
                title: visibility,
                color: unitIoTone(io.input),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final level in unitVisibilities)
                      CatalogButton(
                        selected:
                            (_pendingVisibility ??
                                (io.visibility.isEmpty
                                    ? 'Private'
                                    : io.visibility)) ==
                            level,
                        label: unitVisibilityLabel(language, level),
                        selectedColor: WorkspaceStatusTone.fromVisibility(level)
                            .color,
                        busy: _pendingVisibility == level,
                        onPressed: canEdit && !_busy
                            ? () => _save(visibility: level)
                            : null,
                      ),
                  ],
                ),
              ),
            ),
          if (io.input)
            WorkspaceSurface(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: HintTarget(
                id: 'node-rewrite',
                title: rewrite,
                color: unitIoTone(true),
                child: WorkspaceSwitch(
                  contentPadding: EdgeInsets.zero,
                  title: Text(rewrite),
                  value: _pendingRewrite ?? io.rewritable,
                  activeThumbColor: addColor,
                  activeTrackColor: addColor.withValues(alpha: 0.28),
                  onChanged: canEdit && !_busy
                      ? (value) => _save(rewrite: value)
                      : null,
                ),
              ),
            ),
        ],
      ],
    );
    if (widget.initialIo != null) return content;
    return WorkspacePage(
      title: title,
      subtitle: io?.topic.isNotEmpty == true ? io!.topic : null,
      maxWidth: 720,
      onBack: () => popOrHome(context),
      child: content,
    );
  }

  ({String uuid, String? url, String? userUuid, String? token}) _scope(
    AppModel model,
  ) {
    final target = model.target;
    return (
      uuid: widget.uuid,
      url: target?.url,
      userUuid: target?.userUuid,
      token: target?.token,
    );
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final scope = _scope(model);
    bool current() => mounted && scope == _scope(model);

    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final io = await model.readUnitIo(scope.uuid);
      if (current()) setState(() => _io = io);
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (current()) setState(() => _loading = false);
    }
  }

  Future<void> _save({String? visibility, bool? rewrite}) async {
    final io = _io;
    if (_busy || io == null) return;
    if (visibility != null &&
            visibility == (io.visibility.isEmpty ? 'Private' : io.visibility) ||
        rewrite != null && (!io.input || rewrite == io.rewritable)) {
      return;
    }
    final model = AppScope.of(context);
    final scope = _scope(model);
    bool current() => mounted && scope == _scope(model);

    setState(() {
      _pendingVisibility = visibility;
      _pendingRewrite = rewrite;
      _failure = null;
    });
    widget.onSaving?.call(true);
    try {
      final saved = await model.updateUnitIo(scope.uuid, {
        'visibility_level': ?visibility,
        'is_rewritable_input': ?rewrite,
      });
      if (current()) {
        setState(() => _io = saved);
        widget.onSaved?.call(saved);
      }
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (current()) {
        setState(() {
          _pendingVisibility = null;
          _pendingRewrite = null;
        });
        widget.onSaving?.call(false);
      }
    }
  }
}
