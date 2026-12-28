import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/browser_tab.dart';
import '../../navigation/pick.dart';
import '../../registry/registry_view.dart';
import '../../registry/repo.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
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
    final repositories = page?.repos ?? const <RegistryRepo>[];
    final count = page?.count ?? 0;
    final limit = model.cappedLimit(catalogPageSize);
    final canAdd = !widget.forUnit && model.signedIn;
    CatalogButton addRepository({bool compact = false}) => CatalogButton(
      label: localized(language, 'Добавить репозиторий', 'Add repository'),
      icon: Icons.add,
      iconOnly: compact,
      hint: 'catalog-create',
      primary: true,
      onPressed: () async {
        await context.push('/registry/new');
        if (mounted) retune();
      },
    );
    return CatalogPage(
      language: language,
      title: widget.forUnit
          ? localized(language, 'Выбор репозитория', 'Choose a repository')
          : localized(language, 'Репозитории', 'Repositories'),
      onBack: widget.forUnit ? () => givePick(context, null) : null,
      primaryAction: canAdd ? addRepository() : null,
      compactActions: canAdd ? [addRepository(compact: true)] : null,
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
        CatalogFilterGroup(
          label: localized(language, 'Порядок', 'Sort order'),
          choices: [
            for (final order in repoOrders)
              (
                label: repoOrderLabel(language, order),
                selected: query.order == order,
                onTap: () {
                  if (model.setRepoOrder(order)) retune();
                },
              ),
          ],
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
      results: repositories.isEmpty
          ? null
          : _RepositoryTable(
              model: model,
              repos: repositories,
              picking: widget.forUnit,
              onOpen: _open,
            ),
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
    await context.push(_repoLocation(repo));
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

String _repoLocation(RegistryRepo repo) =>
    '/registry/repo/${Uri.encodeComponent(repo.uuid)}';

class _RepositoryTable extends StatelessWidget {
  const _RepositoryTable({
    required this.model,
    required this.repos,
    required this.picking,
    required this.onOpen,
  });

  final AppModel model;
  final List<RegistryRepo> repos;
  final bool picking;
  final ValueChanged<RegistryRepo> onOpen;

  @override
  Widget build(BuildContext context) {
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    return WorkspaceSurface(
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >=
                680 * MediaQuery.textScalerOf(context).scale(14) / 14;
            Widget line(List<Widget> cells) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(flex: wide ? 5 : 4, child: cells.first),
                  for (final cell in cells.skip(1)) Expanded(child: cell),
                ],
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: workspaceSecondary,
                  ),
                  child: line([
                    _heading(t('Репозиторий', 'Repository')),
                    if (wide) ...[
                      _heading(t('Платформа', 'Platform')),
                      _heading(t('Видимость', 'Visibility')),
                    ],
                    _heading(t('Аппараты', 'Units')),
                    if (wide) _heading(t('Релиз', 'Release')),
                  ]),
                ),
                for (final repo in repos) ...[
                  const Divider(height: 1, color: workspaceBorder),
                  _row(context, repo, line, wide),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _heading(String label) => Semantics(header: true, child: Text(label));

  Widget _row(
    BuildContext context,
    RegistryRepo repo,
    Widget Function(List<Widget>) line,
    bool wide,
  ) {
    final language = model.vault.language;
    final address = repoCaption(repo.repositoryUrl, maxLength: null);
    final title = repo.gitPage?.pathSegments.lastOrNull ?? address;
    final platform = repoPlatformLabel(language, repo.platform);
    final visibility = repoAccessLabel(language, repo.public);
    final visibilityColor = WorkspaceStatusTone.fromVisibility(
      repo.public ? 'Public' : 'Private',
    ).color;
    final count = repo.childUnitCount.toString();
    final release = repo.latestRelease?.tag;
    final fallback = SvgPicture.asset(
      'assets/icons/objects/repo.svg',
      colorFilter: const ColorFilter.mode(hexMuted, BlendMode.srcIn),
    );
    final bytes = model.cachedIcon(repo.iconUuid);
    void open() => onOpen(repo);
    return BrowserTabTarget(
      key: ValueKey('repo:${repo.uuid}'),
      location: picking ? null : _repoLocation(repo),
      child: HintTarget(
        id: 'repo',
        title: title,
        color: hexMuted,
        preferHintOnText: true,
        child: Semantics(
          label: title,
          value: [
            if (title != address) address,
            platform,
            visibility,
            pieceCount(language, repo.childUnitCount),
            ?release,
          ].join(' · '),
          button: picking,
          link: !picking,
          onTap: open,
          excludeSemantics: true,
          child: InkWell(
            onTap: open,
            child: line([
              Row(
                spacing: 10,
                children: [
                  SizedBox.square(
                    dimension: 36,
                    child: bytes == null
                        ? fallback
                        : Image.memory(
                            bytes,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => fallback,
                          ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (title != address || !wide)
                          Text.rich(
                            TextSpan(
                              children: [
                                if (title != address) TextSpan(text: address),
                                if (!wide) ...[
                                  if (title != address)
                                    const TextSpan(text: ' · '),
                                  if (platform.isNotEmpty)
                                    TextSpan(text: '$platform · '),
                                  TextSpan(
                                    text: visibility,
                                    style: TextStyle(color: visibilityColor),
                                  ),
                                  if (release != null)
                                    TextSpan(text: ' · $release'),
                                ],
                              ],
                            ),
                            maxLines: wide ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: workspaceSecondary),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (wide) ...[
                Text(platform.isEmpty ? '—' : platform),
                Text(visibility, style: TextStyle(color: visibilityColor)),
              ],
              Text(count),
              if (wide)
                Text(
                  release ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
