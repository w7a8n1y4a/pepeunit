import 'package:flutter/material.dart';

import '../../account/key_mark.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../instances/directory_user.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/back.dart';
import '../../navigation/escape.dart';
import '../billing/owner_actions.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';
import 'network_row_avatar.dart';

class MemberPage extends StatefulWidget {
  const MemberPage({required this.uuid, this.onBackToDirectory, super.key});

  final String uuid;
  final VoidCallback? onBackToDirectory;

  @override
  State<MemberPage> createState() => _MemberPageState();
}

class _MemberPageState extends State<MemberPage> {
  DirectoryUser? _user;
  String? _failure;
  String? _pending;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final user = _user;
    final onBack = widget.onBackToDirectory;
    final title = localized(language, 'Пользователь', 'User');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (onBack != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CatalogButton(
              key: const ValueKey('instance-back-to-users'),
              label: localized(
                language,
                'К списку пользователей',
                'Back to users',
              ),
              icon: Icons.arrow_back,
              hint: 'back',
              onPressed: onBack,
            ),
          ),
        if (_loading) const LinearProgressIndicator(),
        if (_failure case final failure?)
          CatalogError(
            language: language,
            error: failure,
            retry: user == null && !_loading ? _load : null,
          ),
        if (user != null)
          _details(model, language, user, title, embedded: onBack != null),
        if (user != null &&
            model.target?.ownsInstance == true &&
            model.billingEnabled)
          OwnerAction(
            key: ValueKey((
              model.target?.url,
              model.target?.userUuid,
              user.uuid,
            )),
            userUuid: user.uuid,
          ),
      ],
    );
    return onBack == null
        ? WorkspacePage(
            title: title,
            onBack: () => popOrHome(context),
            child: content,
          )
        : EscapeTarget(kind: EscapeKind.back, onEscape: onBack, child: content);
  }

  Widget _details(
    AppModel model,
    String language,
    DirectoryUser user,
    String fallbackTitle, {
    required bool embedded,
  }) {
    final login = user.login?.trim() ?? '';
    final title = login.isEmpty ? fallbackTitle : login;
    final target = model.target;
    final actions = memberActions(
      owner: target?.ownsInstance ?? false,
      staff: target?.managesPeers ?? false,
      role: user.role,
      status: user.status,
    );
    final commands = [
      (
        'grant',
        localized(language, 'Назначить админом', 'Make admin'),
        Icons.admin_panel_settings_outlined,
        false,
        model.grantMember,
      ),
      (
        'revoke',
        localized(language, 'Снять админа', 'Remove admin'),
        Icons.person_remove_outlined,
        true,
        model.revokeMember,
      ),
      (
        'block',
        localized(language, 'Заблокировать', 'Block'),
        Icons.block,
        true,
        model.blockMember,
      ),
      (
        'unblock',
        localized(language, 'Разблокировать', 'Unblock'),
        Icons.check,
        false,
        model.unblockMember,
      ),
    ];
    return DetailSection(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          HintTarget(
            id: 'card',
            title: title,
            color: networkColor,
            child: Row(
              spacing: 14,
              children: [
                NetworkRowAvatar(
                  image: model.cachedIcon(user.iconUuid),
                  icon: 'assets/icons/sections/account.svg',
                  size: 60,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      WorkspaceStatusText(
                        label: roleLabel(language, user.role),
                        tone: memberRoleTone(user.role),
                      ),
                      WorkspaceStatusText(
                        label: memberStatusLabel(language, user.status),
                        tone: user.status == 'Blocked'
                            ? WorkspaceStatusTone.error
                            : WorkspaceStatusTone.success,
                      ),
                      if (keyMarkFromBase64(user.publicKey)
                          case final fingerprint?)
                        SelectableText(fingerprint),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (id, label, icon, danger, invoke) in commands)
                  if (actions.contains(id))
                    CatalogButton(
                      label: label,
                      icon: icon,
                      hint: embedded ? 'member-$id' : id,
                      busy: _pending == id,
                      danger: danger,
                      onPressed: _pending == null
                          ? () => _run(id, invoke)
                          : null,
                    ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final language = model.vault.language;
    if (widget.uuid.isEmpty) {
      setState(() {
        _loading = false;
        _failure = localized(language, 'Нет пользователя', 'No user');
      });
      return;
    }
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    if (!_loading) {
      setState(() {
        _loading = true;
        _failure = null;
      });
    }
    try {
      final user = await model.readMember(widget.uuid);
      if (!mounted) return;
      setState(() {
        _user = user;
        _loading = false;
        _failure = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  Future<void> _run(
    String id,
    Future<DirectoryUser> Function(String uuid) action,
  ) async {
    if (_pending != null) return;
    setState(() {
      _pending = id;
      _failure = null;
    });
    try {
      final user = await action(widget.uuid);
      if (!mounted) return;
      setState(() {
        _user = user;
        _pending = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pending = null;
        _failure = '$error';
      });
    }
  }
}
