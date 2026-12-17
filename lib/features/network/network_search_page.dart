import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'network_chrome.dart';
import 'network_lists_page.dart';

class NetworkSearchPage extends StatefulWidget {
  const NetworkSearchPage({
    required this.scope,
    this.initialSettings,
    super.key,
  });

  final int scope;
  final String? initialSettings;

  @override
  State<NetworkSearchPage> createState() => _NetworkSearchPageState();
}

class _NetworkSearchPageState extends State<NetworkSearchPage> {
  var _offset = 0;
  late var _showSettings = _opensSettings;

  bool get _opensSettings => switch (widget.initialSettings) {
    '1' || 'allow' || 'deny' => true,
    _ => false,
  };

  @override
  void didUpdateWidget(NetworkSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSettings != oldWidget.initialSettings) {
      _showSettings = _opensSettings;
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final target = model.target;
    final urls = model.visibleInstances();
    final last = urls.isEmpty ? 0 : (urls.length - 1) ~/ catalogPageSize;
    final offset = _offset.clamp(0, last * catalogPageSize);
    return CatalogPage(
      language: language,
      title: localized(language, 'Инстансы', 'Instances'),
      primaryAction: CatalogButton(
        label: localized(language, 'Добавить инстанс', 'Add instance'),
        icon: Icons.add,
        hint: 'catalog-create',
        primary: true,
        onPressed: () => context.push('/peers/add'),
      ),
      actions: [
        CatalogButton(
          label: localized(language, 'Настройки поиска', 'Search settings'),
          icon: Icons.settings_outlined,
          hint: 'settings',
          selected: _showSettings,
          onPressed: () => setState(() => _showSettings = !_showSettings),
        ),
      ],
      search: CatalogSearchField(
        label: localized(language, 'Поиск по адресу', 'Search by address'),
        value: model.query.text,
        fieldKey: const ValueKey('network-search'),
        onChanged: (value) {
          setState(() => _offset = 0);
          model.setSearch(value);
        },
      ),
      filters: [
        CatalogFilterGroup(
          label: localized(language, 'Статус доверия', 'Trust status'),
          choices: [
            for (final status in trustStatuses)
              if (status != 'Blocking' || model.canSeeBlockedPeers)
                (
                  label: trustLabel(language, status),
                  selected: model.query.trust.contains(status),
                  onTap: () {
                    setState(() => _offset = 0);
                    model.toggleTrust(status);
                  },
                ),
          ],
        ),
      ],
      beforeResults: _showSettings
          ? NetworkSearchSettings(
              key: ValueKey(widget.initialSettings),
              initialDeny: switch (widget.initialSettings) {
                'allow' => false,
                'deny' => true,
                _ => null,
              },
            )
          : null,
      pagination: CatalogPagination(
        language: language,
        offset: offset,
        limit: catalogPageSize,
        count: urls.length,
        onStep: (direction) => setState(() {
          _offset = offset + direction * catalogPageSize;
        }),
      ),
      items: [
        for (final url in urls.skip(offset).take(catalogPageSize))
          CatalogCard(
            key: ValueKey('open:$url'),
            title: instanceHost(url),
            detail: model.portraitOf(url)?.version,
            status: target?.url == url
                ? WorkspaceStatus(
                    label: localized(
                      language,
                      'Текущий инстанс',
                      'Current instance',
                    ),
                    tone: WorkspaceStatusTone.success,
                    compact: true,
                  )
                : switch (model.peers[url]?.trust) {
                    final String trust => WorkspaceStatus(
                      label: trustLabel(language, trust),
                      tone: trustStatusTone(trust),
                      compact: true,
                    ),
                    null => null,
                  },
            icon: 'assets/icons/objects/instance.svg',
            hint: 'open',
            location: '/peers/instance?url=${Uri.encodeQueryComponent(url)}',
            portraitInset: true,
            image: model.iconOf(url),
            onTap: () => context.push(
              '/peers/instance?url=${Uri.encodeQueryComponent(url)}',
            ),
          ),
      ],
    );
  }
}
