import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/directory_user.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../navigation/sections.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../code/code_modal.dart';
import '../hex_page.dart';
import '../network/network_chrome.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'units_chrome.dart';

/// The agent chosen on the kind screen: `User` or `Unit`, and its uuid.
typedef AccessPick = ({String kind, String uuid});

/// Grants of one resource: a unit or a node. A tap on a grant removes it.
class AccessPage extends StatefulWidget {
  const AccessPage({
    required this.resourceUuid,
    required this.resourceType,
    required this.scope,
    required this.path,
    this.embedded = false,
    this.onCountChanged,
    super.key,
  });

  final String resourceUuid;
  final String resourceType;
  final int scope;
  final String path;
  final bool embedded;
  final ValueChanged<int>? onCountChanged;

  @override
  State<AccessPage> createState() => _AccessPageState();
}

class _AccessPageState extends State<AccessPage> {
  List<AccessGrant> _grants = const [];
  final _units = <String, Unit>{};
  final _users = <String, DirectoryUser>{};
  String? _failure;
  var _open = false;
  var _loading = true;
  var _page = 0;
  var _choosingKind = false;
  String? _revoking;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(AccessPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope != widget.scope) _page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    if (widget.embedded) return _content(model, language);
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = tailBoard(
      tick: widget.scope,
      page: _page,
      head: const ['add'],
      ids: [for (final grant in _grants) grant.uuid],
      wide: wide,
    );
    final slots = <HexSlot>[
      for (final slot in board.slots) _slot(slot, language, board),
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: (id) => _tap(id), list: true);
  }

  Widget _content(AppModel model, String language) {
    final busy = _loading || _revoking != null;
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failure case final failure?)
          CatalogError(language: language, error: failure, retry: _load),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        DetailSection(
          title: localized(language, 'Доступ к топику', 'Topic access'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CatalogButton(
                  label: localized(language, 'Выдать доступ', 'Grant access'),
                  icon: Icons.person_add_alt,
                  hint: 'topic-grant-add',
                  primary: true,
                  selected: _choosingKind,
                  onPressed: busy
                      ? null
                      : () => setState(() => _choosingKind = !_choosingKind),
                ),
              ),
              if (_choosingKind)
                CatalogGrid(
                  compact: true,
                  items: [
                    CatalogCard(
                      title: localized(language, 'Пользователь', 'User'),
                      icon: 'assets/icons/sections/account.svg',
                      hint: 'topic-grant-user',
                      onTap: () => _pickAgent('User'),
                    ),
                    CatalogCard(
                      title: localized(language, 'Аппарат', 'Unit'),
                      icon: 'assets/icons/sections/micro.svg',
                      hint: 'topic-grant-unit',
                      onTap: () => _pickAgent('Unit'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        if (!_loading && _grants.isEmpty)
          Text(
            localized(
              language,
              'Доступы ещё не выданы',
              'No access granted yet',
            ),
            style: const TextStyle(color: workspaceSecondary),
          ),
        if (_grants.isNotEmpty)
          DetailSection(
            title: localized(language, 'Выданные доступы', 'Granted access'),
            child: CatalogGrid(
              compact: true,
              items: [
                for (final grant in _grants) _grantTile(model, language, grant),
              ],
            ),
          ),
      ],
    );
  }

  CatalogCard _grantTile(AppModel model, String language, AccessGrant grant) {
    final isUnit = grant.agentType == 'Unit';
    final unit = isUnit ? _units[grant.agentUuid] : null;
    final user = isUnit ? null : _users[grant.agentUuid];
    final title = unit?.name ?? user?.login ?? shortId(grant.agentUuid);
    return CatalogCard(
      title: title,
      detail: isUnit
          ? localized(language, 'Аппарат', 'Unit')
          : localized(language, 'Пользователь', 'User'),
      icon: isUnit
          ? 'assets/icons/sections/micro.svg'
          : 'assets/icons/sections/account.svg',
      image: model.cachedIcon(unit?.iconUuid ?? user?.iconUuid),
      hint: 'topic-grant-remove',
      busy: _revoking == grant.uuid,
      onTap: () => _confirmRevoke(grant, language, title),
    );
  }

  Future<void> _confirmRevoke(
    AccessGrant grant,
    String language,
    String title,
  ) async {
    if (_loading || _revoking != null) return;
    final confirmed = await showCodeText(
      context,
      title: localized(language, 'Отозвать доступ?', 'Revoke access?'),
      text: title,
      color: errorColor,
      confirmLabel: localized(language, 'Отозвать', 'Revoke'),
      destructive: true,
    );
    if (mounted && confirmed) await _revoke(grant);
  }

  Future<void> _pickAgent(String kind) async {
    if (_loading || _revoking != null) return;
    final uuid = await openPick<String>(
      context,
      kind == 'User' ? '/units/pick-user' : '/units/pick',
    );
    if (!mounted || uuid == null) return;
    setState(() => _choosingKind = false);
    await _grant((kind: kind, uuid: uuid));
  }

  HexSlot _slot(BoardSlot slot, String language, NetworkBoard board) {
    if (slot.id == 'back') {
      return backSlot(language, q: slot.q, r: slot.r);
    }
    if (slot.id == 'add') {
      return HexSlot(
        id: 'add',
        title: localized(language, 'Добавить', 'Add'),
        color: accessColor,
        busy: _loading,
        q: slot.q,
        r: slot.r,
        icon: 'assets/icons/actions/plus.svg',
      );
    }
    if (slot.id == 'prev' || slot.id == 'next') {
      final forward = slot.id == 'next';
      return pageStepSlot(
        id: slot.id,
        left: !forward,
        language: language,
        color: accessColor,
        q: slot.q,
        r: slot.r,
        page: board.page,
        pages: board.pages,
        enabled: forward ? board.page < board.pages - 1 : board.page > 0,
        onTap: () => setState(() => _page = board.page + (forward ? 1 : -1)),
      );
    }
    AccessGrant? grant;
    for (final item in _grants) {
      if (item.uuid == slot.id) grant = item;
    }
    return _grantCard(slot, language, grant);
  }

  /// A unit grant looks like a unit card, a user grant like a user card.
  /// Until the agent is read, the cell shows its kind and a short uuid.
  HexSlot _grantCard(BoardSlot slot, String language, AccessGrant? grant) {
    final model = AppScope.of(context);
    final isUnit = grant?.agentType == 'Unit';
    if (grant != null) {
      final unit = isUnit ? _units[grant.agentUuid] : null;
      if (unit != null) {
        return unitMark(
          id: slot.id,
          hint: 'grant',
          unit: unit,
          language: language,
          q: slot.q,
          r: slot.r,
          image: model.cachedIcon(unit.iconUuid),
        );
      }
      final user = isUnit ? null : _users[grant.agentUuid];
      if (user != null) {
        return userMark(
          id: slot.id,
          hint: 'grant',
          user: user,
          language: language,
          q: slot.q,
          r: slot.r,
          accent: peopleColor,
          image: model.cachedIcon(user.iconUuid),
        );
      }
    }
    return HexSlot(
      id: slot.id,
      hint: 'grant',
      title: isUnit
          ? localized(language, 'Аппарат', 'Unit')
          : localized(language, 'Пользователь', 'User'),
      footer: grant == null ? null : shortId(grant.agentUuid),
      color: isUnit ? unitsColor : peopleColor,
      q: slot.q,
      r: slot.r,
      icon: isUnit
          ? 'assets/icons/sections/micro.svg'
          : 'assets/icons/sections/account.svg',
    );
  }

  Future<void> _tap(String id) async {
    if (id == 'back') {
      popOrHome(context);
      return;
    }
    if (id == 'error') {
      setState(() => _open = true);
      return;
    }
    if (id == 'add') {
      final picked = await openPick<AccessPick>(context, '/units/access/kind');
      if (picked == null || !mounted) return;
      await _grant(picked);
      return;
    }
    final grant = _grants.where((item) => item.uuid == id).firstOrNull;
    if (grant != null) await _revoke(grant);
  }

  Future<void> _grant(AccessPick picked) async {
    if (_loading || _revoking != null) return;
    setState(() {
      _loading = true;
      _failure = null;
      _open = false;
    });
    try {
      await AppScope.of(context).createAccess(
        agentUuid: picked.uuid,
        agentType: picked.kind,
        resourceUuid: widget.resourceUuid,
        resourceType: widget.resourceType,
      );
      if (mounted) await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  Future<void> _revoke(AccessGrant grant) async {
    if (_loading || _revoking != null) return;
    setState(() {
      _revoking = grant.uuid;
      _failure = null;
      _open = false;
    });
    try {
      await AppScope.of(context).deleteAccess(grant);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _revoking = null);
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
      final page = await model.accessGrants(
        resourceUuid: widget.resourceUuid,
        resourceType: widget.resourceType,
        offset: 0,
        limit: model.pageLimit,
      );
      if (!mounted) return;
      setState(() {
        _grants = page.grants;
        _loading = false;
        _failure = null;
      });
      widget.onCountChanged?.call(page.count);
      for (final grant in page.grants) {
        unawaited(_describe(grant));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  /// Reads the agent of one grant for its card. A refusal leaves the plain
  /// cell; the grant stays removable.
  Future<void> _describe(AccessGrant grant) async {
    final model = AppScope.of(context);
    try {
      if (grant.agentType == 'Unit') {
        if (_units.containsKey(grant.agentUuid)) return;
        final unit = await model.readUnit(grant.agentUuid);
        if (!mounted) return;
        setState(() => _units[grant.agentUuid] = unit);
      } else {
        if (_users.containsKey(grant.agentUuid)) return;
        final user = await model.readMember(grant.agentUuid);
        if (!mounted) return;
        setState(() => _users[grant.agentUuid] = user);
      }
    } catch (_) {
      // The cell keeps the kind and the short uuid.
    }
  }
}

/// Chooses who gets access. A tap opens that agent's search; the chosen
/// agent goes back to the grant list.
class AccessKindPage extends StatelessWidget {
  const AccessKindPage({super.key});

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final placed = cardBoard(const ['User', 'Unit'], wide: wide);
    return HexPage(
      slots: [
        for (final slot in placed)
          slot.id == 'back'
              ? backSlot(language, q: slot.q, r: slot.r)
              : HexSlot(
                  id: slot.id,
                  hint: slot.id == 'User' ? 'user' : 'unit',
                  title: slot.id == 'User'
                      ? localized(language, 'Пользователь', 'User')
                      : localized(language, 'Аппарат', 'Unit'),
                  color: slot.id == 'User' ? peopleColor : unitsColor,
                  q: slot.q,
                  r: slot.r,
                  icon: slot.id == 'User'
                      ? 'assets/icons/sections/account.svg'
                      : 'assets/icons/sections/micro.svg',
                ),
      ],
      onTap: (id) => _tap(context, id),
    );
  }

  Future<void> _tap(BuildContext context, String id) async {
    if (id == 'back') {
      givePick(context, null);
      return;
    }
    if (id != 'User' && id != 'Unit') return;
    final uuid = id == 'User'
        ? await openPick<String>(context, '/units/pick-user', nested: true)
        : await openPick<String>(context, '/units/pick', nested: true);
    if (uuid == null || !context.mounted) return;
    final AccessPick picked = (kind: id, uuid: uuid);
    givePick(context, picked);
  }
}
