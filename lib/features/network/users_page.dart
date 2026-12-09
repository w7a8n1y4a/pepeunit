import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/key_mark.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/directory_user.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import 'network_chrome.dart';

class UsersPage extends StatefulWidget {
  const UsersPage({required this.scope, this.pick = false, super.key});

  final int scope;
  final bool pick;

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> with PagedSearch<UsersPage> {
  @override
  int scopeOf(UsersPage widget) => widget.scope;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final query = model.userQuery;
    final page = model.directory;
    final count = page?.count ?? 0;
    final limit = model.cappedLimit(catalogPageSize);
    return CatalogPage(
      language: language,
      title: widget.pick
          ? localized(language, 'Выбор пользователя', 'Choose a user')
          : localized(language, 'Пользователи', 'Users'),
      onBack: widget.pick
          ? () => givePick(context, null)
          : () => popOrHome(context),
      search: CatalogSearchField(
        label: localized(language, 'Поиск по логину', 'Search by username'),
        value: query.text,
        fieldKey: const ValueKey('member-search'),
        onChanged: (text) {
          model.setUserSearch(text);
          searchLater();
        },
      ),
      filters: [
        CatalogFilterGroup(
          label: localized(language, 'Роль', 'Role'),
          choices: [
            for (final role in userRoles)
              (
                label: roleLabel(language, role),
                selected: query.roles.contains(role),
                onTap: () {
                  if (model.toggleUserRole(role)) retune();
                },
              ),
          ],
        ),
        CatalogFilterGroup(
          label: localized(language, 'Статус', 'Status'),
          choices: [
            for (final status in userStatuses)
              (
                label: memberStatusLabel(language, status),
                selected: query.statuses.contains(status),
                onTap: () {
                  if (model.toggleUserStatus(status)) retune();
                },
              ),
          ],
        ),
        CatalogSort(
          language: language,
          order: query.order,
          labelOf: (value) => memberOrderLabel(language, value),
          onChanged: (value) {
            if (model.setUserOrder(value)) retune();
          },
        ),
      ],
      pagination: CatalogPagination(
        language: language,
        offset: offset,
        limit: limit,
        count: count,
        busy: loading,
        onStep: (direction) =>
            step(direction, limit: limit, count: count, capacity: limit),
      ),
      busy: loading,
      failure: failure,
      retry: load,
      items: [
        for (final user in page?.users ?? const <DirectoryUser>[])
          CatalogCard(
            key: ValueKey('user:${user.uuid}'),
            title: user.login ?? keyMarkFromBase64(user.publicKey) ?? user.uuid,
            detail: [
              roleLabel(language, user.role),
              if (user.status == 'Blocked')
                memberStatusLabel(language, user.status),
            ].join(' · '),
            detailColor: user.status == 'Blocked' ? errorColor : null,
            icon: 'assets/icons/sections/account.svg',
            hint: 'user',
            image: model.cachedIcon(user.iconUuid),
            onTap: () => _open(user.uuid),
          ),
      ],
    );
  }

  Future<void> _open(String uuid) async {
    if (widget.pick) {
      givePick(context, uuid);
      return;
    }
    await context.push(
      '/peers/users/member?uuid=${Uri.encodeQueryComponent(uuid)}',
    );
    if (mounted) load();
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    final fresh = await model.loadDirectory(
      offset: offset,
      limit: model.cappedLimit(catalogPageSize),
    );
    return fresh ? () {} : null;
  }
}
