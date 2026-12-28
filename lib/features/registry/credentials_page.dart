import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../secret_visibility.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';

class CredentialsPage extends StatelessWidget {
  const CredentialsPage({required this.uuid, this.embedded = false, super.key});

  final String uuid;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final target = AppScope.of(context).target;
    return _CredentialsForm(
      key: ValueKey((target?.url, target?.userUuid, uuid)),
      uuid: uuid,
      embedded: embedded,
    );
  }
}

class _CredentialsForm extends StatefulWidget {
  const _CredentialsForm({
    super.key,
    required this.uuid,
    required this.embedded,
  });

  final String uuid;
  final bool embedded;

  @override
  State<_CredentialsForm> createState() => _CredentialsFormState();
}

class _CredentialsFormState extends State<_CredentialsForm> {
  final _name = TextEditingController();
  final _token = TextEditingController();
  String? _status;
  String? _failure;
  bool _saving = false;
  bool _loading = true;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final status = credentialStatusLabel(language, _status ?? '');
    final enabled = !_loading && !_saving;
    final tokenLabel = localized(language, 'Токен', 'Token');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        Text(
          localized(
            language,
            'Эти данные используются для доступа к приватному репозиторию.',
            'These credentials are used to access the private repository.',
          ),
        ),
        if (_loading || _saving) const LinearProgressIndicator(minHeight: 2),
        if (_failure case final error?)
          CatalogError(language: language, error: error),
        if (status.isNotEmpty)
          WorkspaceStatus(
            label: status,
            tone: switch (_status) {
              'Valid' => WorkspaceStatusTone.success,
              'NotVerified' => WorkspaceStatusTone.warning,
              _ => WorkspaceStatusTone.fromResult(_status),
            },
          ),
        TextField(
          key: const ValueKey('repo-name'),
          controller: _name,
          enabled: enabled,
          onChanged: (_) => setState(() => _saved = false),
          decoration: InputDecoration(
            labelText: localized(language, 'Имя', 'Name'),
            isCollapsed: false,
            border: const OutlineInputBorder(),
            enabledBorder: const OutlineInputBorder(
              borderSide: BorderSide(color: workspaceBorder),
            ),
            contentPadding: const EdgeInsets.all(12),
          ),
        ),
        SecretVisibility(
          enabled: enabled,
          builder: (obscure, toggle) => TextField(
            key: const ValueKey('repo-token'),
            controller: _token,
            enabled: enabled,
            obscureText: obscure,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            onChanged: (_) => setState(() => _saved = false),
            onSubmitted: enabled ? (_) => _save() : null,
            decoration: InputDecoration(
              labelText: tokenLabel,
              isCollapsed: false,
              border: const OutlineInputBorder(),
              enabledBorder: const OutlineInputBorder(
                borderSide: BorderSide(color: workspaceBorder),
              ),
              contentPadding: const EdgeInsets.all(12),
              suffixIcon: toggle,
            ),
          ),
        ),
        CatalogButton(
          label: localized(language, 'Сохранить', 'Save'),
          icon: Icons.check,
          hint: 'button-save',
          primary: true,
          onPressed: enabled ? _save : null,
        ),
        if (_saved)
          WorkspaceStatus(
            label: localized(
              language,
              'Учётные данные сохранены.',
              'Credentials saved.',
            ),
            tone: WorkspaceStatusTone.success,
            live: true,
          ),
      ],
    );
    if (widget.embedded) return content;
    return WorkspacePage(
      title: localized(language, 'Учётные данные', 'Credentials'),
      maxWidth: 700,
      onBack: () => popOrHome(context),
      child: WorkspaceSurface(
        padding: const EdgeInsets.all(16),
        child: content,
      ),
    );
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    try {
      final credentials = await model.readRepoCredentials(widget.uuid);
      if (!mounted) return;
      _name.text = credentials?.username ?? '';
      _token.text = credentials?.token ?? '';
      setState(() => _status = credentials?.status);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _loading) return;
    final username = _name.text.trim();
    final token = _token.text.trim();
    if (username.isEmpty || token.isEmpty) {
      const problem = LocalFailure(
        'Нужны имя и токен',
        'Name and token are required',
      );
      setState(() => _failure = '$problem');
      return;
    }
    final model = AppScope.of(context);
    setState(() {
      _saving = true;
      _failure = null;
      _saved = false;
    });
    try {
      await model.saveRepoCredentials(widget.uuid, username, token);
      if (!mounted) return;
      setState(() => _saved = true);
      await _load();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
