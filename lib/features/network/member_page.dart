import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../account/key_mark.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/directory_user.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/back.dart';
import '../../navigation/escape.dart';
import '../hex_page.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';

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
  var _open = false;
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
    final color = networkColor;
    final target = model.target;
    final user = _user;
    final actions = user == null
        ? const <String>['card']
        : memberActions(
            owner: target?.ownsInstance ?? false,
            staff: target?.managesPeers ?? false,
            role: user.role,
            status: user.status,
          );
    if (widget.onBackToDirectory case final onBack?) {
      return _embedded(model, language, user, actions, onBack);
    }
    final wide = hexWide(MediaQuery.sizeOf(context));
    final placed = cardBoard(actions, wide: wide);
    final slots = <HexSlot>[
      for (final slot in placed)
        _slot(slot, language, color, user, model.cachedIcon(user?.iconUuid)),
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: (id) => _tap(id, language));
  }

  Widget _embedded(
    AppModel model,
    String language,
    DirectoryUser? user,
    List<String> actions,
    VoidCallback onBack,
  ) {
    final image = model.cachedIcon(user?.iconUuid);
    const icon = 'assets/icons/sections/account.svg';
    final login = user?.login?.trim() ?? '';
    return EscapeTarget(
      kind: EscapeKind.back,
      onEscape: onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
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
            DetailSection(
              title: login.isNotEmpty
                  ? login
                  : localized(language, 'Пользователь', 'User'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Row(
                    spacing: 14,
                    children: [
                      SizedBox.square(
                        dimension: 60,
                        child: image == null
                            ? SvgPicture.asset(icon)
                            : Image.memory(
                                image,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) =>
                                    SvgPicture.asset(icon),
                              ),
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
                  if (actions.length > 1)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (id, label, icon) in [
                          (
                            'grant',
                            localized(
                              language,
                              'Назначить админом',
                              'Make admin',
                            ),
                            Icons.admin_panel_settings_outlined,
                          ),
                          (
                            'revoke',
                            localized(language, 'Снять админа', 'Remove admin'),
                            Icons.person_remove_outlined,
                          ),
                          (
                            'block',
                            localized(language, 'Заблокировать', 'Block'),
                            Icons.block,
                          ),
                          (
                            'unblock',
                            localized(language, 'Разблокировать', 'Unblock'),
                            Icons.check,
                          ),
                        ])
                          if (actions.contains(id))
                            CatalogButton(
                              label: label,
                              icon: icon,
                              hint: 'member-$id',
                              busy: _pending == id,
                              danger: id == 'revoke' || id == 'block',
                              onPressed: _pending == null
                                  ? () => _tap(id, language)
                                  : null,
                            ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  HexSlot _slot(
    BoardSlot slot,
    String language,
    Color color,
    DirectoryUser? user,
    Uint8List? image,
  ) {
    switch (slot.id) {
      case 'back':
        return backSlot(language, q: slot.q, r: slot.r);
      case 'card':
        if (user == null) {
          return HexSlot(
            id: 'card',
            title: localized(language, 'Пользователь', 'User'),
            color: color,
            busy: _loading,
            q: slot.q,
            r: slot.r,
            icon: 'assets/icons/sections/account.svg',
            tappable: false,
          );
        }
        return userMark(
          id: 'card',
          user: user,
          language: language,
          q: slot.q,
          r: slot.r,
          accent: color,
          image: image,
          tappable: false,
          busy: _loading,
        );
      case 'grant':
        return _action(
          slot,
          language,
          'Назначить админом',
          'Make admin',
          color,
          'assets/icons/actions/admin.svg',
        );
      case 'revoke':
        return _action(
          slot,
          language,
          'Снять админа',
          'Remove admin',
          errorColor,
          'assets/icons/actions/demote.svg',
        );
      case 'block':
        return _action(
          slot,
          language,
          'Заблокировать',
          'Block',
          errorColor,
          'assets/icons/actions/ban.svg',
        );
      case 'unblock':
        return _action(
          slot,
          language,
          'Разблокировать',
          'Unblock',
          color,
          'assets/icons/actions/check.svg',
        );
      default:
        return HexSlot(
          id: slot.id,
          title: slot.id,
          color: color,
          q: slot.q,
          r: slot.r,
        );
    }
  }

  HexSlot _action(
    BoardSlot slot,
    String language,
    String ru,
    String en,
    Color color,
    String icon,
  ) {
    return HexSlot(
      id: slot.id,
      title: localized(language, ru, en),
      color: color,
      busy: _pending == slot.id,
      q: slot.q,
      r: slot.r,
      icon: icon,
    );
  }

  Future<void> _tap(String id, String language) async {
    switch (id) {
      case 'back':
        popOrHome(context);
      case 'error':
        setState(() => _open = true);
      case 'grant':
        await _run('grant', (model, uuid) => model.grantMember(uuid));
      case 'revoke':
        await _run('revoke', (model, uuid) => model.revokeMember(uuid));
      case 'block':
        await _run('block', (model, uuid) => model.blockMember(uuid));
      case 'unblock':
        await _run('unblock', (model, uuid) => model.unblockMember(uuid));
    }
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
    Future<DirectoryUser> Function(AppModel model, String uuid) action,
  ) async {
    if (_pending != null) return;
    setState(() {
      _pending = id;
      _failure = null;
      _open = false;
    });
    try {
      final user = await action(AppScope.of(context), widget.uuid);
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
