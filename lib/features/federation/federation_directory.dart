import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../federation/directory.dart';
import '../../instances/dashboard.dart';
import '../../instances/portrait.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../network/network_chrome.dart';
import '../network/network_directory_table.dart';
import '../network/network_instances_table.dart';
import '../workspace/catalog_page.dart';
import '../workspace/statistics_strip.dart';
import '../workspace/workspace_page.dart';

class FederationStatisticsStrip extends StatelessWidget {
  const FederationStatisticsStrip(this.summary, {super.key});

  final FederationSummary summary;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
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
        federationCounts(
          language,
          'federation',
          groupBySource: true,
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
  bool groupBySource = false,
  int? users,
  int? units,
  int? topics,
  int? repos,
  int? internal,
  int? external,
}) {
  String t(String ru, String en) => localized(language, ru, en);
  final tiles = [
    for (final (key, label, value, color) in [
      ('users', t('Пользователи', 'Users'), users, const Color(0xFFF4A5C3)),
      ('units', t('Аппараты', 'Units'), units, const Color(0xFF89C9FF)),
      ('topics', 'I/O', topics, const Color(0xFF9ED493)),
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
  ];
  if (!groupBySource) return WorkspaceStatisticsStrip(id: id, tiles: tiles);
  Widget group(String label, List<StatisticsTile> counts) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text(label, style: const TextStyle(color: workspaceSecondary)),
      WorkspaceStatisticsStrip(id: id, tiles: counts, minimumTileWidth: 90),
    ],
  );
  final network = group(
    t('Текущий и доверенные инстансы', 'This instance and trusted peers'),
    tiles.sublist(0, 3),
  );
  final local = group(
    t('Только текущий инстанс', 'This instance only'),
    tiles.sublist(3),
  );
  return LayoutBuilder(
    builder: (context, bounds) {
      final scale = layoutTextScalerOf(context).scale(14) / 14;
      if (bounds.maxWidth < 740 * scale) {
        return Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [network, local],
        );
      }
      return Row(
        spacing: 16,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: network),
          Expanded(child: local),
        ],
      );
    },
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
  var _order = const NetworkInstanceOrder.federation();

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final search = _text.trim().toLowerCase();
    final known = model
        .directoryPeers(search, moderation: widget.moderation)
        .where((peer) => _trust == null || peer.trust == _trust);
    final rows = <NetworkInstanceRow>[];
    if (!widget.moderation && _trust == null) {
      for (final url in model.visibleInstances(searched: false)) {
        final current = url == model.target?.url;
        if ((!current && model.peers.containsKey(url)) ||
            !url.toLowerCase().contains(search)) {
          continue;
        }
        rows.add(
          NetworkInstanceRow.address(
            url,
            PublicDashboardPeer.fromDirectory(
              url,
              portrait: model.portraitOf(url),
            ),
            favorite: current,
            reached:
                current &&
                model.federationSummary != null &&
                model.targetProfileFailure == null &&
                model.moderationFailure == null,
          ),
        );
      }
    }
    rows.addAll(known.map(NetworkInstanceRow.fromPeer));
    rows.sort(
      widget.moderation ? (a, b) => a.title.compareTo(b.title) : _order.compare,
    );
    final last = rows.isEmpty ? 0 : (rows.length - 1) ~/ catalogPageSize;
    final offset = _offset.clamp(0, last * catalogPageSize);
    final page = rows.skip(offset).take(catalogPageSize).toList();
    return CatalogPage(
      title: t('Инстансы', 'Instances'),
      language: language,
      embedded: true,
      busy: model.moderationBusy,
      failure: model.moderationFailure,
      retry: model.refreshFederation,
      beforeResults: model.federationScanPending
          ? WorkspaceStatusText(
              label: t(
                'Опрос продолжается в фоне. Обновите сводку позже.',
                'Polling continues in the background. Refresh the overview later.',
              ),
              tone: WorkspaceStatusTone.pending,
              live: true,
            )
          : null,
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
      pagination: rows.length <= catalogPageSize
          ? null
          : CatalogPagination(
              language: language,
              offset: offset,
              limit: catalogPageSize,
              count: rows.length,
              onStep: (direction) => setState(
                () => _offset = offset + direction * catalogPageSize,
              ),
            ),
      results: page.isEmpty
          ? null
          : widget.moderation
          ? _moderation(page, language)
          : NetworkInstancesTable(
              language: language,
              federation: true,
              rows: page,
              order: _order,
              onSort: (order) => setState(() {
                _order = order;
                _offset = 0;
              }),
            ),
    );
  }

  Widget _moderation(List<NetworkInstanceRow> rows, String language) {
    String t(String ru, String en) => localized(language, ru, en);
    NetworkDirectoryEntry entry(PeerHead peer) {
      final path = '/peers/view/${peer.uuid}';
      return (
        key: 'peer:${peer.uuid}',
        title: peer.label,
        image: peer.image,
        location: path,
        open: () => context.push(path),
        detail: [
          peer.local ? 'Local' : 'Global',
          if (peer.portrait?.version.isNotEmpty == true) peer.portrait!.version,
          if (!peer.local && peer.keyHash.isNotEmpty)
            shortFingerprint(peer.keyHash),
          if (peer.connected) t('Подключён', 'Connected'),
        ].join(' · '),
        detailTone: null,
        status: trustLabel(language, peer.trust),
        statusTone: trustStatusTone(peer.trust),
      );
    }

    return NetworkDirectoryTable(
      headings: (
        t('Инстанс', 'Instance'),
        t('Тип и версия', 'Type and version'),
        t('Доверие', 'Trust'),
      ),
      entries: [
        for (final row in rows)
          if (row.peer case final peer?) entry(peer),
      ],
      icon: 'assets/icons/objects/instance.svg',
      hint: 'federation-peer',
    );
  }
}
