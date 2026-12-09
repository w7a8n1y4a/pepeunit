import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/instance.dart';
import '../../instances/portrait.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import 'network_chrome.dart';

class NetworkSearchPage extends StatefulWidget {
  const NetworkSearchPage({required this.scope, super.key});

  final int scope;

  @override
  State<NetworkSearchPage> createState() => _NetworkSearchPageState();
}

class _NetworkSearchPageState extends State<NetworkSearchPage> {
  var _offset = 0;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final target = model.target;
    final staff = target?.managesPeers == true;
    final urls = model.visibleInstances();
    final last = urls.isEmpty ? 0 : (urls.length - 1) ~/ catalogPageSize;
    final offset = _offset.clamp(0, last * catalogPageSize);
    return CatalogPage(
      language: language,
      title: localized(language, 'Инстансы', 'Instances'),
      actions: [
        CatalogButton(
          label: localized(language, 'Добавить инстанс', 'Add instance'),
          icon: Icons.add,
          hint: 'catalog-create',
          primary: true,
          onPressed: () => context.push('/peers/add'),
        ),
        if (model.signedIn)
          CatalogButton(
            label: localized(language, 'Пользователи', 'Users'),
            icon: Icons.group_outlined,
            hint: 'users',
            onPressed: () => context.push('/peers/users'),
          ),
        CatalogButton(
          label: localized(language, 'Настройки поиска', 'Search settings'),
          icon: Icons.settings_outlined,
          hint: 'settings',
          onPressed: () => context.push('/peers/search/settings'),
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
        if (staff)
          CatalogFilterGroup(
            label: localized(language, 'Статус доверия', 'Trust status'),
            choices: [
              for (final status in trustStatuses)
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
            detail: [
              if (target?.url == url)
                localized(language, 'Текущий инстанс', 'Current instance')
              else if (model.peers[url]?.trust case final trust?)
                trustLabel(language, trust),
              ?model.portraitOf(url)?.version,
            ].where((part) => part.isNotEmpty).join(' · '),
            detailColor: target?.url == url ? addColor : null,
            icon: 'assets/icons/objects/instance.svg',
            hint: 'open',
            image: model.iconOf(url),
            onTap: () => context.push(
              '/peers/instance?url=${Uri.encodeQueryComponent(url)}',
            ),
          ),
      ],
    );
  }
}
