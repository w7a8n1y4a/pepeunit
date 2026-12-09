import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../../navigation/pick.dart';
import '../../registry/registry_view.dart';
import '../../registry/repo.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import 'registry_chrome.dart';

/// Repository catalog. The unit form also opens it to choose a repository.
class RegistryPage extends StatefulWidget {
  const RegistryPage({required this.scope, this.forUnit = false, super.key});

  final int scope;
  final bool forUnit;

  @override
  State<RegistryPage> createState() => _RegistryPageState();
}

class _RegistryPageState extends State<RegistryPage>
    with PagedSearch<RegistryPage> {
  @override
  int scopeOf(RegistryPage widget) => widget.scope;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final query = model.repoQuery;
    final page = model.registry;
    final count = page?.count ?? 0;
    final limit = model.cappedLimit(catalogPageSize);
    return CatalogPage(
      language: language,
      title: widget.forUnit
          ? localized(language, 'Выбор репозитория', 'Choose a repository')
          : localized(language, 'Репозитории', 'Repositories'),
      onBack: widget.forUnit ? () => givePick(context, null) : null,
      primaryAction: !widget.forUnit && model.signedIn
          ? CatalogButton(
              label: localized(
                language,
                'Добавить репозиторий',
                'Add repository',
              ),
              icon: Icons.add,
              hint: 'catalog-create',
              primary: true,
              onPressed: () async {
                await context.push('/registry/new');
                if (mounted) retune();
              },
            )
          : null,
      search: CatalogSearchField(
        label: localized(
          language,
          'Поиск по репозиториям',
          'Search repositories',
        ),
        value: query.text,
        fieldKey: const ValueKey('registry-search'),
        onChanged: (text) {
          model.setRepoSearch(text);
          searchLater();
        },
      ),
      filters: [
        CatalogFilterGroup(
          label: localized(language, 'Видимость', 'Visibility'),
          choices: [
            for (final kind in repoKinds)
              (
                label: repoKindLabel(language, kind),
                selected: query.kinds.contains(kind),
                onTap: () {
                  if (model.toggleRepoKind(kind)) retune();
                },
              ),
          ],
        ),
        CatalogFilterGroup(
          label: localized(language, 'Манифест', 'Manifest'),
          choices: [
            for (final has in const [true, false])
              (
                label: has
                    ? localized(language, 'С манифестом', 'With manifest')
                    : localized(language, 'Без манифеста', 'Without manifest'),
                selected: query.hasManifest == has,
                onTap: () {
                  model.setRepoManifest(query.hasManifest == has ? null : has);
                  retune();
                },
              ),
          ],
        ),
        CatalogSort(
          language: language,
          order: query.order,
          labelOf: (value) => repoOrderLabel(language, value),
          onChanged: (value) {
            if (model.setRepoOrder(value)) retune();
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
        for (final repo in page?.repos ?? const <RegistryRepo>[])
          CatalogCard(
            key: ValueKey('repo:${repo.uuid}'),
            title: repoCaption(repo.repositoryUrl),
            detail:
                '${repoAccessLabel(language, repo.public)} · '
                '${pieceCount(language, repo.childUnitCount)}',
            icon: 'assets/icons/objects/repo.svg',
            hint: 'repo',
            image: model.cachedIcon(repo.iconUuid),
            onTap: () => _open(repo),
          ),
      ],
    );
  }

  Future<void> _open(RegistryRepo repo) async {
    if (widget.forUnit) {
      if (context.canPop()) {
        givePick(context, repo);
      } else {
        context.push('/units/new?repo=${repo.uuid}', extra: repo);
      }
      return;
    }
    await context.push('/registry/repo/${repo.uuid}');
    if (mounted) load();
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    final fresh = await model.loadRegistry(
      offset: offset,
      limit: model.cappedLimit(catalogPageSize),
    );
    return fresh ? () {} : null;
  }
}
