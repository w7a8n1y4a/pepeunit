import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/directory.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../network/network_chrome.dart';
import '../network/network_row_avatar.dart';
import '../units/unit_connection.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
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
    final portrait = peer.portrait;
    final owner = model.target!.ownsInstance;
    final staff = model.target!.managesPeers;
    final connected = peer.connected;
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
    return WorkspacePage(
      title: peer.label,
      subtitle: [
        peer.local ? 'Local' : 'Global',
        ?portrait?.version,
        ?portrait?.license,
      ].where((part) => part.isNotEmpty).join(' · '),
      onBack: () => popOrHome(context),
      actions: [
        if (!peer.local && instanceSite(peer.url) != null)
          CatalogButton(
            label: t('Открыть по адресу', 'Open by address'),
            icon: Icons.open_in_new,
            hint: 'open-peer-url',
            onPressed: () => context.push(
              '/peers/instance?url=${Uri.encodeQueryComponent(canonicalInstanceUrl(peer.url))}',
            ),
          ),
        CatalogButton(
          label: t('Обновить', 'Refresh'),
          icon: Icons.refresh,
          hint: 'moderation-refresh',
          onPressed: model.moderationBusy ? null : model.refreshFederation,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (failure != null) CatalogError(language: language, error: failure),
          if (model.moderationBusy) const LinearProgressIndicator(minHeight: 2),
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
          WorkspaceSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    NetworkRowAvatar(
                      size: 60,
                      image: peer.image,
                      icon: 'assets/icons/objects/instance.svg',
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [
                          Wrap(
                            spacing: 14,
                            runSpacing: 4,
                            children: [
                              WorkspaceStatusText(
                                label: trustLabel(language, peer.trust),
                                tone: trustStatusTone(peer.trust),
                              ),
                              WorkspaceStatusText(
                                label: connected
                                    ? t(
                                        'Прямой поток открыт',
                                        'Direct stream open',
                                      )
                                    : t(
                                        'Нет прямого потока',
                                        'No direct stream',
                                      ),
                                tone: connected
                                    ? WorkspaceStatusTone.success
                                    : WorkspaceStatusTone.neutral,
                              ),
                              if (peer.lastPing case final ping?)
                                Text(
                                  '${ping.toStringAsFixed(1)} ${t('мс', 'ms')}',
                                ),
                            ],
                          ),
                          if (peer.keyHash.isNotEmpty)
                            SelectableText(peer.keyHash),
                        ],
                      ),
                    ),
                  ],
                ),
                if (peer.blockReason case final reason?)
                  Text(_reasons(language)[reason] ?? reason),
                if (peer.lastSuccessDatetime case final timestamp?)
                  Text('${t('Последний обмен', 'Last exchange')} · $timestamp'),
                if (peer.collectionStatus case final status?)
                  Text(
                    [
                      status,
                      ?peer.collectionError,
                      '${t('Успешных подряд', 'Consecutive successes')} · ${peer.consecutiveSuccessCount}',
                    ].join(' · '),
                  ),
                if (portrait != null &&
                    (portrait.email.isNotEmpty ||
                        portrait.telegramContact.isNotEmpty))
                  SelectableText(
                    [
                      portrait.email,
                      portrait.telegramContact,
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                if (peer.relays.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(t('Шлюзы', 'Gateways')),
                      for (final hash in peer.relays) _gateway(model, hash),
                    ],
                  ),
                if (staff)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (!peer.blocked && model.federationEnabled)
                        button('scan', t('Опрос', 'Poll'), Icons.sync),
                      if (owner) ...[
                        if (peer.trust == 'Pending' &&
                            isFingerprint(peer.keyHash))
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
                  ),
              ],
            ),
          ),
          if (peer.trusted && model.federationEnabled)
            DetailSection(
              title: t('Поиск на инстансе', 'Search this instance'),
              child: PeerSearch(
                key: ValueKey((
                  model.target?.url,
                  model.target?.userUuid,
                  peer.keyHash,
                )),
                peer: peer,
                onInput: (input) async {
                  if (await showUnitConnection(context, remoteInput: input) &&
                      context.mounted) {
                    context.push('/links?status=Pending');
                  }
                },
              ),
            ),
        ],
      ),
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
