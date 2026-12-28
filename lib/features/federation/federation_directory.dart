import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/directory.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../network/network_chrome.dart';
import '../network/network_directory_table.dart';
import '../workspace/catalog_page.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';

class FederationStatisticsStrip extends StatelessWidget {
  const FederationStatisticsStrip(this.summary, {super.key});

  final FederationSummary summary;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final s = summary;
    return Column(
      spacing: 10,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!s.enabled)
          Text(
            t(
              'Федерация отключена на этом инстансе.',
              'Federation is disabled on this instance.',
            ),
          ),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            for (final (label, value, tone) in [
              (
                t('Инстансы', 'Instances'),
                s.total,
                WorkspaceStatusTone.neutral,
              ),
              (
                t('Подключены', 'Connected'),
                s.connected,
                WorkspaceStatusTone.success,
              ),
              (
                t('Доверенные', 'Trusted'),
                s.trusted,
                WorkspaceStatusTone.success,
              ),
              (t('Новые', 'New'), s.newPeers, WorkspaceStatusTone.neutral),
              (t('Ожидают', 'Pending'), s.pending, WorkspaceStatusTone.pending),
              if (model.canSeeBlockedPeers)
                (
                  t('Заблокированы', 'Blocked'),
                  s.blocked,
                  WorkspaceStatusTone.error,
                ),
            ])
              WorkspaceStatusText(label: '$label · $value', tone: tone),
          ],
        ),
        Text(
          t(
            'По карточкам доверенных инстансов',
            'Totals from trusted instance profiles',
          ),
          style: const TextStyle(color: workspaceSecondary),
        ),
        federationCounts(
          language,
          'federation',
          users: s.users,
          units: s.units,
          topics: s.topics,
          repos: s.repos,
          internal: s.internalLinks,
          external: s.externalLinks,
        ),
      ],
    );
  }
}

Widget federationCounts(
  String language,
  String id, {
  int? users,
  int? units,
  int? topics,
  int? repos,
  int? internal,
  int? external,
}) {
  String t(String ru, String en) => localized(language, ru, en);
  return WorkspaceStatisticsStrip(
    id: id,
    tiles: [
      for (final (key, label, value, color) in [
        ('users', t('Пользователи', 'Users'), users, const Color(0xFFF4A5C3)),
        ('units', t('Аппараты', 'Units'), units, const Color(0xFF89C9FF)),
        ('topics', t('Топики', 'Topics'), topics, const Color(0xFF9ED493)),
        (
          'repos',
          t('Репозитории', 'Repositories'),
          repos,
          const Color(0xFFC5B3FF),
        ),
        (
          'internal',
          t('Внутренние связи', 'Internal links'),
          internal,
          const Color(0xFF68DBC8),
        ),
        (
          'external',
          t('Внешние связи', 'External links'),
          external,
          const Color(0xFFFFC580),
        ),
      ])
        StatisticsTile(
          id: key,
          label: label,
          value: value?.toString() ?? '—',
          color: color,
        ),
    ],
  );
}

class FederationDirectory extends StatefulWidget {
  const FederationDirectory({this.moderation = false, super.key});

  final bool moderation;

  @override
  State<FederationDirectory> createState() => _FederationDirectoryState();
}

class _FederationDirectoryState extends State<FederationDirectory> {
  int _offset = 0;
  String? _trust;
  String _text = '';

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final search = _text.trim().toLowerCase();
    final known =
        model
            .directoryPeers(search, moderation: widget.moderation)
            .where((peer) => _trust == null || peer.trust == _trust)
            .toList()
          ..sort((a, b) => a.label.compareTo(b.label));
    final entries = <NetworkDirectoryEntry>[];
    NetworkDirectoryEntry entry(
      String key,
      String title,
      String detail,
      String status,
      WorkspaceStatusTone tone,
      String path, {
      PeerHead? peer,
      String? url,
    }) => (
      key: key,
      title: title,
      image: peer?.image ?? (url == null ? null : model.iconOf(url)),
      location: path,
      open: () => context.push(path),
      detail: detail,
      detailTone: null,
      status: status,
      statusTone: tone,
    );
    if (!widget.moderation && _trust == null) {
      for (final url in model.visibleInstances(searched: false)) {
        final current = url == model.target?.url;
        if ((!current && model.peers.containsKey(url)) ||
            !url.toLowerCase().contains(search)) {
          continue;
        }
        entries.add(
          entry(
            'open:$url',
            instanceSite(url)?.authority ?? instanceHost(url),
            model.portraitOf(url)?.version ?? '—',
            current
                ? t('Избранный', 'Favorite')
                : t('Адрес клиента', 'Saved address'),
            WorkspaceStatusTone.neutral,
            '/peers/instance?url=${Uri.encodeQueryComponent(url)}',
            url: url,
          ),
        );
      }
    }
    for (final peer in known) {
      final label = peer.local ? 'Local' : 'Global';
      final detail = [
        label,
        if (peer.portrait?.version.isNotEmpty == true) peer.portrait!.version,
        if (!peer.local && peer.keyHash.isNotEmpty)
          shortFingerprint(peer.keyHash),
        if (peer.connected) t('Подключён', 'Connected'),
      ].join(' · ');
      entries.add(
        entry(
          'peer:${peer.uuid}',
          peer.label,
          detail,
          trustLabel(language, peer.trust),
          trustStatusTone(peer.trust),
          '/peers/view/${peer.uuid}',
          peer: peer,
        ),
      );
    }
    final last = entries.isEmpty ? 0 : (entries.length - 1) ~/ catalogPageSize;
    final offset = _offset.clamp(0, last * catalogPageSize);
    return CatalogPage(
      title: t('Инстансы', 'Instances'),
      language: language,
      embedded: true,
      busy: model.moderationBusy,
      failure: model.moderationFailure,
      retry: model.refreshFederation,
      search: CatalogSearchField(
        label: t('Адрес или отпечаток', 'Address or fingerprint'),
        fieldKey: ValueKey(
          widget.moderation ? 'instance-peers-search' : 'network-search',
        ),
        value: _text,
        onChanged: (value) => setState(() {
          _text = value;
          _offset = 0;
        }),
      ),
      filters: [
        CatalogFilterGroup(
          label: t('Статус доверия', 'Trust status'),
          choices: [
            for (final trust in <String?>[null, ...federationStatuses])
              if (trust != 'Blocked' || model.canSeeBlockedPeers)
                (
                  label: trust == null
                      ? t('Все', 'All')
                      : trustLabel(language, trust),
                  selected: trust == _trust,
                  onTap: () => setState(() {
                    _trust = trust;
                    _offset = 0;
                  }),
                ),
          ],
        ),
      ],
      pagination: entries.length <= catalogPageSize
          ? null
          : CatalogPagination(
              language: language,
              offset: offset,
              limit: catalogPageSize,
              count: entries.length,
              onStep: (direction) => setState(
                () => _offset = offset + direction * catalogPageSize,
              ),
            ),
      results: entries.isEmpty
          ? null
          : NetworkDirectoryTable(
              headings: (
                t('Инстанс', 'Instance'),
                t('Тип и версия', 'Type and version'),
                t('Доверие', 'Trust'),
              ),
              entries: entries.skip(offset).take(catalogPageSize).toList(),
              icon: 'assets/icons/objects/instance.svg',
              hint: 'federation-peer',
            ),
    );
  }
}
