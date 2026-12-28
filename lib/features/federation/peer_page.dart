import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/directory.dart';
import '../../hive/hex_scene.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../network/network_chrome.dart';
import '../workspace/app_shell.dart';
import '../workspace/avatar_editor.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/detail_tabs.dart';
import '../workspace/workspace_dialog.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'federation_directory.dart';
import 'peer_search.dart';

class PeerPage extends StatefulWidget {
  const PeerPage({required this.uuid, super.key});
  final String uuid;

  @override
  State<PeerPage> createState() => _PeerPageState();
}

class _PeerPageState extends State<PeerPage> {
  String? _busy;
  String? _failure;

  Future<void> _act(String action, PeerHead peer) async {
    if (_busy != null) return;
    final model = AppScope.of(context);
    final target = model.target;
    final token = target?.token;
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    String? reason;
    if (action != 'scan') {
      var matched = false;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => WorkspaceDialog(
            title: peer.label,
            width: 510,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (action == 'Trust') ...[
                  Text(
                    t(
                      'Сверьте отпечаток с владельцем инстанса по независимому каналу. Введите полученный SHA-256.',
                      'Verify the fingerprint with the instance owner over an independent channel. Enter their SHA-256.',
                    ),
                  ),
                  TextField(
                    key: const ValueKey('verify-fingerprint'),
                    decoration: InputDecoration(
                      labelText: t('Отпечаток ключа', 'Key fingerprint'),
                    ),
                    onChanged: (value) => update(
                      () => matched =
                          value.trim().toLowerCase() == peer.keyHash &&
                          isFingerprint(peer.keyHash),
                    ),
                  ),
                ] else if (action == 'Blocked')
                  WorkspaceSelect<String>(
                    label: t('Причина блокировки', 'Block reason'),
                    value: reason,
                    options: [
                      for (final entry in _reasons(language).entries)
                        WorkspaceSelectOption(entry.key, entry.value),
                    ],
                    onChanged: (value) => update(() => reason = value),
                  )
                else if (action == 'Pending')
                  Text(
                    peer.blocked
                        ? t(
                            'Снять блокировку? Доверие нужно будет подтвердить отдельно.',
                            'Unblock this instance? Trust will still need to be verified.',
                          )
                        : t(
                            'Перевести инстанс в ожидание? Обмен возобновится после подтверждения доверия.',
                            'Move this instance to pending? Exchange will resume after trust is confirmed.',
                          ),
                  )
                else
                  Text(
                    t(
                      'Удалить инстанс? Зависимые внешние связи могут быть удалены вместе с ним.',
                      'Remove this instance? External links that depend on it may also be removed.',
                    ),
                  ),
              ],
            ),
            actions: [
              CatalogButton(
                label: t('Отмена', 'Cancel'),
                hint: 'button-close',
                onPressed: () => Navigator.pop(context, false),
              ),
              CatalogButton(
                label: t('Подтвердить', 'Confirm'),
                hint: 'confirm-peer',
                primary: true,
                danger: action == 'delete' || action == 'Blocked',
                onPressed:
                    action == 'Trust' && !matched ||
                        action == 'Blocked' && reason == null
                    ? null
                    : () => Navigator.pop(context, true),
              ),
            ],
          ),
        ),
      );
      if (!mounted ||
          confirmed != true ||
          model.target != target ||
          model.target?.token != token) {
        return;
      }
    }
    setState(() {
      _busy = action;
      _failure = null;
    });
    try {
      if (action == 'delete' || action == 'scan') {
        await model.managePeer(peer, delete: action == 'delete');
        if (mounted && action == 'delete') popOrHome(context);
      } else {
        await model.moderatePeer(peer, action, reason: reason);
      }
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Map<String, String> _reasons(String language) => {
    'ExcessiveLoad': localized(language, 'Перегрузка', 'Excessive load'),
    'AbnormalTraffic': localized(
      language,
      'Аномальный трафик',
      'Abnormal traffic',
    ),
    'SuspectedFraud': localized(
      language,
      'Подозрение на обман',
      'Suspected fraud',
    ),
    'Other': localized(language, 'Другая причина', 'Other'),
  };

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final peer = model.peerById(widget.uuid);
    final failure = _failure ?? model.moderationFailure;
    if (peer == null ||
        !model.signedIn ||
        peer.blocked && !model.canSeeBlockedPeers) {
      return WorkspacePage(
        title: t('Инстанс', 'Instance'),
        onBack: () => popOrHome(context),
        child: model.networkBusy || model.moderationBusy
            ? const LinearProgressIndicator(minHeight: 2)
            : failure != null
            ? CatalogError(
                language: language,
                error: failure,
                retry: model.refreshFederation,
              )
            : Text(
                model.signedIn
                    ? t('Инстанс не найден.', 'Instance not found.')
                    : model.notSignedIn,
              ),
      );
    }
    final session = model.target!;
    final searchable = peer.trusted && model.federationEnabled;
    return _PeerWorkspace(
      key: ValueKey((
        session.url,
        session.userUuid,
        identityHashCode(session.token),
        peer.uuid,
        peer.keyHash,
        searchable,
      )),
      peer: peer,
      searchable: searchable,
      failure: failure,
      overview: _overview(model, peer),
    );
  }

  Widget _overview(AppModel model, PeerHead peer) {
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final portrait = peer.portrait;
    final owner = model.target!.ownsInstance;
    final staff = model.target!.managesPeers;
    Widget button(
      String action,
      String label,
      IconData icon, {
      bool danger = false,
    }) => CatalogButton(
      key: ValueKey('peer-action:$action'),
      label: label,
      icon: icon,
      hint: 'manage-peer',
      danger: danger,
      busy: _busy == action,
      primary: action == 'Trust',
      onPressed: _busy != null || model.moderationBusy
          ? null
          : () => _act(action, peer),
    );

    final moderation = [
      if (staff) ...[
        if (!peer.blocked && model.federationEnabled)
          button('scan', t('Опрос', 'Poll'), Icons.sync),
        if (owner) ...[
          if (peer.trust == 'Pending' && isFingerprint(peer.keyHash))
            button(
              'Trust',
              t('Доверять', 'Trust'),
              Icons.verified_user_outlined,
            ),
          if (peer.trusted || peer.blocked)
            button(
              'Pending',
              peer.blocked
                  ? t('Разблокировать', 'Unblock')
                  : t('Отозвать доверие', 'Revoke trust'),
              Icons.pause_circle_outline,
            ),
          if (!peer.blocked)
            button(
              'Blocked',
              t('Блокировать', 'Block'),
              Icons.block,
              danger: true,
            ),
          button(
            'delete',
            t('Удалить', 'Delete'),
            Icons.delete_outline,
            danger: true,
          ),
        ],
      ],
    ];
    return Column(
      spacing: 14,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (portrait != null)
          federationCounts(
            language,
            'peer',
            users: portrait.users,
            units: portrait.units,
            topics: portrait.unitIos,
            repos: portrait.repos,
            internal: portrait.internalLinks,
            external: portrait.externalLinks,
          ),
        DetailSection(
          title: t('Федерация', 'Federation'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  WorkspaceStatusText(
                    label: peer.connected
                        ? t('Прямой поток открыт', 'Direct stream open')
                        : t('Нет прямого потока', 'No direct stream'),
                    tone: peer.connected
                        ? WorkspaceStatusTone.success
                        : WorkspaceStatusTone.neutral,
                  ),
                  if (peer.lastPing case final ping?)
                    Text('${ping.toStringAsFixed(1)} ${t('мс', 'ms')}'),
                ],
              ),
              if (peer.keyHash.isNotEmpty) ...[
                Text(
                  t('Отпечаток ключа', 'Key fingerprint'),
                  style: const TextStyle(color: workspaceSecondary),
                ),
                SelectableText(peer.keyHash),
              ],
              if (peer.blockReason case final reason?)
                Text(_reasons(language)[reason] ?? reason),
              if (peer.lastSuccessDatetime case final timestamp?)
                Text('${t('Последний обмен', 'Last exchange')} · $timestamp'),
              if (peer.collectionStatus case final status?)
                Text(
                  [
                    switch (status) {
                      'Success' => t('Успешно', 'Succeeded'),
                      'Timeout' => t('Время ожидания истекло', 'Timed out'),
                      'Blocking' => trustLabel(language, status),
                      'Error' => t('Ошибка', 'Error'),
                      _ => status,
                    },
                    ?peer.collectionError,
                    '${t('Успешных подряд', 'Consecutive successes')} · ${peer.consecutiveSuccessCount}',
                  ].join(' · '),
                ),
              if (moderation.isNotEmpty)
                Wrap(spacing: 8, runSpacing: 6, children: moderation),
            ],
          ),
        ),
        if (peer.relays.isNotEmpty)
          DetailSection(
            title: t('Шлюзы', 'Gateways'),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [for (final hash in peer.relays) _gateway(model, hash)],
            ),
          ),
        if (portrait != null &&
            (portrait.name.isNotEmpty || portrait.description.isNotEmpty))
          DetailSection(
            title: t('Об инстансе', 'About this instance'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (portrait.name.isNotEmpty) SelectableText(portrait.name),
                if (portrait.description.isNotEmpty)
                  SelectableText(portrait.description),
              ],
            ),
          ),
        if (portrait != null &&
            (portrait.email.isNotEmpty || portrait.telegramContact.isNotEmpty))
          DetailSection(
            title: t('Контактная информация', 'Contact information'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (portrait.email.isNotEmpty) SelectableText(portrait.email),
                if (portrait.telegramContact.isNotEmpty)
                  SelectableText(portrait.telegramContact),
              ],
            ),
          ),
      ],
    );
  }

  Widget _gateway(AppModel model, String hash) {
    final peer = model.federationPeers
        .where((p) => p.keyHash == hash)
        .firstOrNull;
    return peer == null
        ? SelectableText(shortFingerprint(hash))
        : CatalogButton(
            label: peer.label,
            hint: 'federation-peer',
            onPressed: () => context.push('/peers/view/${peer.uuid}'),
          );
  }
}

enum _Section { overview, units, users }

class _PeerWorkspace extends StatefulWidget {
  const _PeerWorkspace({
    required this.peer,
    required this.searchable,
    required this.overview,
    required this.failure,
    super.key,
  });

  final PeerHead peer;
  final bool searchable;
  final Widget overview;
  final String? failure;

  @override
  State<_PeerWorkspace> createState() => _PeerWorkspaceState();
}

class _PeerWorkspaceState extends State<_PeerWorkspace> {
  final _scroll = ScrollController(keepScrollOffset: false);
  WorkspaceScrollTargets? _targets;
  var _section = _Section.overview;
  PeerUser? _creator;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final targets = WorkspaceScrollTargets.maybeOf(context);
    if (!identical(_targets, targets)) {
      _targets?.unregister(_scroll);
      _targets = targets;
    }
    targets?.register(_scroll, ModalRoute.of(context));
  }

  @override
  void dispose() {
    _targets?.unregister(_scroll);
    _scroll.dispose();
    super.dispose();
  }

  void _resetScroll() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _select(_Section section, {PeerUser? creator}) {
    setState(() {
      _section = section;
      _creator = creator;
    });
    _resetScroll();
  }

  Widget _portrait(String language) {
    final peer = widget.peer;
    final portrait = peer.portrait;
    return DetailPortrait(
      key: const ValueKey('peer-portrait'),
      portrait: AvatarEditor(
        image: peer.image,
        icon: 'assets/icons/objects/instance.svg',
        language: language,
        hint: 'instance-avatar',
        editable: false,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          WorkspaceStatusText(
            label: trustLabel(language, peer.trust),
            tone: trustStatusTone(peer.trust),
          ),
          Text(
            [
              peer.local ? 'Local' : 'Global',
              if (portrait != null && portrait.version.isNotEmpty)
                'v${portrait.version}',
            ].join(' · '),
            style: const TextStyle(color: workspaceSecondary),
          ),
          if (portrait != null && portrait.license.isNotEmpty)
            Text(
              portrait.license,
              style: const TextStyle(color: workspaceSecondary),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final peer = widget.peer;
    String t(String ru, String en) => localized(language, ru, en);
    DetailTab<_Section> tab(
      _Section section,
      String label,
      String icon,
      IconData fallback,
    ) => DetailTab(
      value: section,
      label: label,
      hint: 'peer-${section.name}',
      icon: fallback,
      leading: SvgPicture.asset(
        'assets/icons/$icon.svg',
        width: 22,
        height: 22,
        colorFilter: ColorFilter.mode(
          section == _section ? networkColor : hexMuted,
          BlendMode.srcIn,
        ),
      ),
      accent: section == _section ? networkColor : workspaceSecondary,
    );
    final tabs = DetailTabs<_Section>(
      label: t('Раздел инстанса', 'Instance section'),
      value: _section,
      tabs: [
        tab(
          _Section.overview,
          t('Обзор', 'Overview'),
          'objects/instance',
          Icons.info_outline,
        ),
        if (widget.searchable) ...[
          tab(
            _Section.units,
            t('Аппараты', 'Units'),
            'sections/micro',
            Icons.devices,
          ),
          tab(
            _Section.users,
            t('Пользователи', 'Users'),
            'objects/users',
            Icons.people_outline,
          ),
        ],
      ],
      onChanged: _select,
    );
    final selector = widget.searchable
        ? tabs.selector(
            key: const ValueKey('peer-sections'),
            hintColor: networkColor,
          )
        : null;
    final portrait = _portrait(language);
    final content = _section == _Section.overview
        ? widget.overview
        : PeerSearch(
            key: ValueKey((_section, _creator?.uuid)),
            peer: peer,
            users: _section == _Section.users,
            creator: _creator,
            onCreatorChanged: (creator) =>
                _select(_Section.units, creator: creator),
            onNavigate: _resetScroll,
          );
    Widget body(bool compact) => Column(
      spacing: 14,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.failure case final error?)
          CatalogError(language: language, error: error),
        if (model.moderationBusy) const LinearProgressIndicator(minHeight: 2),
        if (model.federationScanPending)
          WorkspaceStatusText(
            label: t(
              'Опрос продолжается в фоне. Обновите карточку позже.',
              'Polling continues in the background. Refresh the profile later.',
            ),
            tone: WorkspaceStatusTone.pending,
            live: true,
          ),
        if (compact && _section == _Section.overview) portrait,
        content,
      ],
    );
    final canOpen = !peer.local && instanceSite(peer.url) != null;
    List<Widget> actions(bool compact) => [
      CatalogButton(
        label: t('Обновить', 'Refresh'),
        icon: Icons.refresh,
        hint: 'moderation-refresh',
        iconOnly: compact,
        onPressed: model.moderationBusy ? null : model.refreshFederation,
      ),
      if (canOpen)
        CatalogButton(
          key: const ValueKey('peer-open-address'),
          label: t('Открыть по адресу', 'Open by address'),
          icon: Icons.star_border_rounded,
          hint: 'open-peer-url',
          iconOnly: compact,
          primary: true,
          onPressed: () => context.push(
            '/peers/instance?url=${Uri.encodeQueryComponent(canonicalInstanceUrl(peer.url))}',
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, viewport) {
        final compact =
            viewport.maxWidth < detailSideMinWidth || viewport.maxHeight < 300;
        return WorkspacePage(
          title: peer.label,
          onBack: () => popOrHome(context),
          actions: actions(false),
          compactActions: actions(true),
          scrollable: false,
          contentBuilder: compact
              ? (context, header, padding, _) => SingleChildScrollView(
                  controller: _scroll,
                  primary: false,
                  padding: padding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      if (selector != null) ...[
                        selector,
                        const SizedBox(height: 12),
                      ],
                      body(true),
                    ],
                  ),
                )
              : null,
          child: compact
              ? const SizedBox.shrink()
              : DetailViewport(
                  controller: _scroll,
                  compactNavigation: selector,
                  side: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [portrait, if (widget.searchable) tabs.sidebar()],
                  ),
                  content: (_, _, compact) => body(compact),
                ),
        );
      },
    );
  }
}
