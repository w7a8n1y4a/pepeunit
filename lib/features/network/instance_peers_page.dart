import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../federation/federation_directory.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';
import 'network_directory_table.dart';

class InstancePeersPage extends StatefulWidget {
  const InstancePeersPage({super.key});

  @override
  State<InstancePeersPage> createState() => _InstancePeersPageState();
}

class _InstancePeersPageState extends State<InstancePeersPage> {
  var _offset = 0;
  var _text = '';
  String? _trust;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).refreshModerationPeers();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String peerLocation(String url) => Uri(
      path: '/peers/instance',
      queryParameters: {'url': url, 'section': 'peer-moderation'},
    ).toString();
    final canAdd = model.canTrackPeer;
    final knownPeers = model.moderationPeers;
    final title = localized(language, 'Модерация инстансов', 'Peer moderation');
    final search = _text.trim().toLowerCase();
    final peers = knownPeers.where((peer) {
      return (_trust == null || peer.trust == _trust) &&
          peer.url.toLowerCase().contains(search);
    }).toList()..sort((first, second) => first.url.compareTo(second.url));
    final last = peers.isEmpty ? 0 : (peers.length - 1) ~/ catalogPageSize;
    final offset = _offset.clamp(0, last * catalogPageSize);
    final refresh = model.moderationBusy ? null : model.refreshModerationPeers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            final compact =
                bounds.maxWidth < 560 * workspaceLabelScale(context);
            return Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                CatalogButton(
                  label: localized(language, 'Обновить список', 'Refresh list'),
                  icon: Icons.refresh,
                  iconOnly: compact,
                  hint: 'moderation-refresh',
                  onPressed: refresh,
                ),
                if (canAdd)
                  CatalogButton(
                    label: localized(
                      language,
                      'Добавить инстанс',
                      'Add instance',
                    ),
                    icon: Icons.add,
                    iconOnly: compact,
                    hint: 'moderation-add',
                    primary: true,
                    onPressed: () => context.push('/peers/track'),
                  ),
              ],
            );
          },
        ),
        if (model.federationApiAvailable)
          const FederationDirectory(moderation: true)
        else
          CatalogPage(
            language: language,
            title: title,
            embedded: true,
            busy: model.moderationBusy,
            failure: model.moderationFailure,
            retry: refresh,
            emptyLabel: knownPeers.isEmpty
                ? localized(
                    language,
                    'Список соседних инстансов пока пуст.',
                    'The peer list is empty.',
                  )
                : localized(
                    language,
                    'Нет инстансов по выбранным условиям.',
                    'No peers match these filters.',
                  ),
            search: CatalogSearchField(
              label: localized(
                language,
                'Поиск по адресу',
                'Search by address',
              ),
              value: _text,
              fieldKey: const ValueKey('instance-peers-search'),
              onChanged: (value) => setState(() {
                _text = value;
                _offset = 0;
              }),
            ),
            beforeResults: WorkspaceSurface(
              padding: const EdgeInsets.all(14),
              child: CatalogFilterGroup(
                label: localized(language, 'Статус доверия', 'Trust status'),
                choices: [
                  for (final status in const <String?>[null, ...trustStatuses])
                    (
                      label: status == null
                          ? localized(language, 'Все', 'All')
                          : trustLabel(language, status),
                      selected: _trust == status,
                      onTap: () => setState(() {
                        _trust = status;
                        _offset = 0;
                      }),
                    ),
                ],
              ),
            ),
            pagination: CatalogPagination(
              language: language,
              offset: offset,
              limit: catalogPageSize,
              count: peers.length,
              busy: model.moderationBusy,
              onStep: (direction) => setState(() {
                _offset = offset + direction * catalogPageSize;
              }),
            ),
            results: peers.isEmpty
                ? null
                : NetworkDirectoryTable(
                    key: const ValueKey('instance-moderation-table'),
                    headings: (
                      localized(language, 'Домен', 'Domain'),
                      localized(language, 'Версия', 'Version'),
                      localized(language, 'Статус доверия', 'Trust status'),
                    ),
                    icon: 'assets/icons/objects/instance.svg',
                    hint: 'moderation-peer',
                    entries: [
                      for (final peer
                          in peers.skip(offset).take(catalogPageSize))
                        (
                          key: 'open:${peer.url}',
                          title:
                              instanceSite(peer.url)?.authority ??
                              instanceHost(peer.url),
                          image: model.iconOf(peer.url),
                          location: peerLocation(peer.url),
                          open: () => context.push(peerLocation(peer.url)),
                          detail: switch (model.portraitOf(peer.url)?.version) {
                            final version? when version.isNotEmpty => version,
                            _ => '—',
                          },
                          detailTone: null,
                          status: trustLabel(language, peer.trust),
                          statusTone: trustStatusTone(peer.trust),
                        ),
                    ],
                  ),
          ),
      ],
    );
  }
}
