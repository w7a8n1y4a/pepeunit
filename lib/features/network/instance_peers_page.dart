import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';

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
    final owner = model.target?.ownsInstance == true;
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
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                CatalogButton(
                  label: localized(language, 'Обновить список', 'Refresh list'),
                  icon: Icons.refresh,
                  hint: 'moderation-refresh',
                  onPressed: refresh,
                ),
                if (owner)
                  CatalogButton(
                    label: localized(
                      language,
                      'Добавить инстанс',
                      'Add instance',
                    ),
                    icon: Icons.add,
                    hint: 'moderation-add',
                    primary: true,
                    onPressed: () => context.push('/peers/track'),
                  ),
              ],
            ),
          ],
        ),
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
            label: localized(language, 'Поиск по адресу', 'Search by address'),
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
          items: [
            for (final peer in peers.skip(offset).take(catalogPageSize))
              CatalogCard(
                key: ValueKey('open:${peer.url}'),
                title: instanceHost(peer.url),
                status: WorkspaceStatus(
                  label: trustLabel(language, peer.trust),
                  tone: trustStatusTone(peer.trust),
                  compact: true,
                ),
                icon: 'assets/icons/objects/instance.svg',
                hint: 'moderation-peer',
                portraitInset: true,
                image: model.iconOf(peer.url),
                onTap: () => context.push(
                  Uri(
                    path: '/peers/instance',
                    queryParameters: {
                      'url': peer.url,
                      'section': 'peer-moderation',
                    },
                  ).toString(),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
