import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../instances/directory_user.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../billing/metrics.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'member_page.dart';
import 'network_chrome.dart';
import 'network_directory_table.dart';

class UsersPage extends StatefulWidget {
  const UsersPage({
    required this.scope,
    this.pick = false,
    this.embedded = false,
    this.onDirectoryNavigation,
    super.key,
  });

  final int scope;
  final bool pick;
  final bool embedded;
  final VoidCallback? onDirectoryNavigation;

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> with PagedSearch<UsersPage> {
  String? _member;

  @override
  int scopeOf(UsersPage widget) => widget.scope;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final query = model.userQuery;
    final page = model.directory;
    final users = page?.users ?? const <DirectoryUser>[];
    final showBalances =
        model.target?.ownsInstance == true &&
        model.billingEnabled &&
        users.any((user) => user.balances != null);
    final count = page?.count ?? 0;
    final limit = model.cappedLimit(catalogPageSize);
    if (_member case final uuid?) {
      return MemberPage(
        uuid: uuid,
        onBackToDirectory: () {
          setState(() => _member = null);
          widget.onDirectoryNavigation?.call();
          load();
        },
      );
    }
    final title = widget.pick
        ? localized(language, 'Выбор пользователя', 'Choose a user')
        : widget.embedded
        ? localized(language, 'Пользователи инстанса', 'Instance users')
        : localized(language, 'Пользователи', 'Users');
    final catalog = CatalogPage(
      language: language,
      title: title,
      embedded: widget.embedded,
      onBack: widget.embedded
          ? null
          : widget.pick
          ? () => givePick(context, null)
          : () => popOrHome(context),
      search: CatalogSearchField(
        label: localized(
          language,
          'Логин или часть хэша',
          'Username or part of a hash',
        ),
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
      results: widget.pick || users.isEmpty
          ? null
          : NetworkDirectoryTable(
              key: const ValueKey('instance-users-table'),
              headings: (
                localized(language, 'Логин', 'Username'),
                localized(language, 'Роль', 'Role'),
                localized(language, 'Статус', 'Status'),
              ),
              icon: 'assets/icons/sections/account.svg',
              hint: 'user',
              additionalColumn: !showBalances
                  ? null
                  : (
                      heading: localized(language, 'Баланс', 'Balance'),
                      cell: (index) {
                        final user = users[index];
                        final funds = user.balances;
                        if (funds == null) {
                          return (label: '—', child: const Text('—'));
                        }
                        final pair = BalancePair(
                          bonus: funds.bonus,
                          main: funds.main,
                          unit: model.vault.billingUnit,
                          textKey: ValueKey('user-balance:${user.uuid}'),
                        );
                        return (label: pair.label(language), child: pair);
                      },
                    ),
              entries: [
                for (final user in users)
                  _directoryEntry(model, language, user),
              ],
            ),
      items: [
        if (widget.pick)
          for (final user in users)
            CatalogCard(
              key: ValueKey('user:${user.uuid}'),
              title: user.label,
              detail: roleLabel(language, user.role),
              detailColor: memberRoleTone(user.role).color,
              status: user.status == 'Blocked'
                  ? WorkspaceStatusText(
                      label: memberStatusLabel(language, user.status),
                      tone: WorkspaceStatusTone.error,
                      compact: true,
                    )
                  : null,
              icon: 'assets/icons/sections/account.svg',
              hint: 'user',
              image: model.cachedIcon(user.iconUuid),
              onTap: () => _open(user.uuid),
            ),
      ],
    );
    if (!widget.embedded) return catalog;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        catalog,
      ],
    );
  }

  NetworkDirectoryEntry _directoryEntry(
    AppModel model,
    String language,
    DirectoryUser user,
  ) {
    final uuid = user.uuid;
    final canOpen =
        uuid != model.target?.userUuid ||
        (model.target?.ownsInstance == true && model.billingEnabled);
    return (
      key: 'user:$uuid',
      title: user.label,
      image: model.cachedIcon(user.iconUuid),
      location: canOpen ? _location(uuid) : null,
      open: canOpen ? () => _open(uuid) : null,
      detail: roleLabel(language, user.role),
      detailTone: memberRoleTone(user.role),
      status: memberStatusLabel(language, user.status),
      statusTone: user.status == 'Blocked'
          ? WorkspaceStatusTone.error
          : WorkspaceStatusTone.success,
    );
  }

  String _location(String uuid) =>
      '/peers/users/member?uuid=${Uri.encodeQueryComponent(uuid)}';

  Future<void> _open(String uuid) async {
    if (widget.pick) {
      givePick(context, uuid);
      return;
    }
    if (widget.embedded) {
      setState(() => _member = uuid);
      widget.onDirectoryNavigation?.call();
      return;
    }
    await context.push(_location(uuid));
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
