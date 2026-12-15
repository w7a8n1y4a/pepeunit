import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';

/// Browse releases in a repository or return a tag to a unit form.
class RepositoryTagsPage extends StatefulWidget {
  const RepositoryTagsPage({
    required this.repoUuid,
    required this.branch,
    required this.pick,
    required this.scope,
    required this.path,
    this.branches = const [],
    this.embedded = false,
    this.repository,
    this.refreshRevision = 0,
    super.key,
  });

  final String repoUuid;
  final String? branch;
  final List<String> branches;
  final bool pick;
  final String path;
  final int scope;
  final bool embedded;
  final RegistryRepo? repository;
  final int refreshRevision;

  @override
  State<RepositoryTagsPage> createState() => _RepositoryTagsPageState();
}

class _RepositoryTagsPageState extends State<RepositoryTagsPage>
    with PagedSearch<RepositoryTagsPage> {
  var _count = 0;
  var _search = '';
  var _releasesOnly = false;
  var _showFilters = false;
  late String? _branch = widget.branch;
  List<RepoTag> _rows = const [];

  @override
  int scopeOf(RepositoryTagsPage widget) => widget.scope;

  @override
  bool canLoad(AppModel model) => model.signedIn && widget.repoUuid.isNotEmpty;

  @override
  void didUpdateWidget(RepositoryTagsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final branchChanged = widget.branch != oldWidget.branch;
    if (!branchChanged && widget.refreshRevision == oldWidget.refreshRevision) {
      return;
    }
    if (branchChanged) _branch = widget.branch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (branchChanged) {
        retune();
      } else {
        load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final limit = model.cappedLimit(catalogPageSize);
    final title = localized(language, 'Версии', 'Versions');
    final search = CatalogSearchField(
      label: localized(language, 'Поиск по тегу', 'Search by tag'),
      fieldKey: const ValueKey('tag-search'),
      value: _search,
      onChanged: (text) {
        _search = text;
        searchLater();
      },
    );
    final pagination = _count > 0
        ? CatalogPagination(
            language: language,
            offset: offset,
            limit: limit,
            count: _count,
            busy: loading,
            onStep: (direction) =>
                step(direction, limit: limit, count: _count, capacity: limit),
          )
        : null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (widget.pick)
          CatalogToolbar(
            search: search,
            controls: _filters(language),
            pagination: pagination,
          )
        else ...[
          _browseToolbar(language, search, pagination),
          if (_showFilters)
            WorkspaceSurface(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: _filters(language),
              ),
            ),
        ],
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (failure case final error?)
          CatalogError(language: language, error: error, retry: load),
        if (_rows.isNotEmpty && widget.pick)
          WorkspaceSurface(
            child: Column(
              children: [
                for (var index = 0; index < _rows.length; index++) ...[
                  if (index != 0)
                    const Divider(height: 1, color: workspaceBorder),
                  _tag(_rows[index], language),
                ],
              ],
            ),
          )
        else if (_rows.isNotEmpty)
          for (final row in _rows) WorkspaceSurface(child: _tag(row, language))
        else if (!loading && failure == null)
          Text(localized(language, 'Версии не найдены', 'No versions found')),
      ],
    );
    if (widget.embedded) return content;
    return WorkspacePage(
      title: title,
      onBack: widget.pick
          ? () => givePick(context, null)
          : () => popOrHome(context),
      child: content,
    );
  }

  Widget _browseToolbar(
    String language,
    Widget search,
    CatalogPagination? pagination,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 440;
      final filter = CatalogButton(
        label: localized(language, 'Фильтры', 'Filters'),
        hint: 'catalog-filters',
        icon: Icons.tune,
        iconOnly: compact,
        selected: _showFilters || _releasesOnly || _branch != widget.branch,
        onPressed: () => setState(() => _showFilters = !_showFilters),
      );
      final narrow =
          constraints.maxWidth < 296 ||
          (compact && MediaQuery.textScalerOf(context).scale(16) > 22);
      return narrow
          ? CatalogToolbar(
              search: search,
              controls: [filter],
              pagination: pagination,
            )
          : Row(
              spacing: 8,
              children: [
                Expanded(child: search),
                filter,
                ?pagination,
              ],
            );
    },
  );

  List<Widget> _filters(String language) {
    final branchLabel = localized(language, 'Ветка', 'Branch');
    return [
      if (widget.branches.isNotEmpty)
        SizedBox(
          width: 168,
          child: HintTarget(
            id: 'choice',
            title: branchLabel,
            color: workspaceSecondary,
            child: WorkspaceSelect<String>(
              label: branchLabel,
              value: _branch ?? '',
              options: [
                WorkspaceSelectOption(
                  '',
                  localized(language, 'Все ветки', 'All branches'),
                ),
                for (final branch in {...widget.branches, ?_branch})
                  WorkspaceSelectOption(branch, branch),
              ],
              onChanged: (value) {
                _branch = value.isEmpty ? null : value;
                retune();
              },
            ),
          ),
        )
      else if (_branch case final branch?)
        Text('$branchLabel · $branch'),
      CatalogButton(
        hint: 'releases',
        label: localized(language, 'Только релизы', 'Releases only'),
        icon: Icons.flag_outlined,
        selected: _releasesOnly,
        onPressed: () {
          _releasesOnly = !_releasesOnly;
          retune();
        },
      ),
    ];
  }

  Widget _tag(RepoTag row, String language) {
    final status = row.hasRelease
        ? localized(language, 'Релиз', 'Release')
        : localized(language, 'Без релиза', 'No release');
    final date = row.releasePublishDatetime?.toIso8601String().split('T').first;
    final metadata = [
      status,
      if (row.hasRelease) pieceCount(language, row.assetCount),
      if (row.hasRelease && date != null) date,
    ].join(' · ');
    final git = widget.repository?.tagPage(row.tag, released: row.hasRelease);
    final VoidCallback? onTap = widget.pick
        ? (!loading ? () => givePick(context, row) : null)
        : git == null
        ? null
        : () => AppScope.of(context).openExternal(git);
    return HintTarget(
      id: 'tag',
      title: row.tag,
      color: hexMuted,
      child: Semantics(
        label: row.tag,
        value: metadata,
        button: widget.pick,
        link: !widget.pick && git != null,
        excludeSemantics: true,
        onTap: onTap,
        child: ListTile(
          leading: Icon(
            row.hasRelease ? Icons.new_releases_outlined : Icons.label_outline,
            color: row.hasRelease ? addColor : hexMuted,
          ),
          title: Text(row.tag),
          subtitle: Text(metadata),
          trailing: widget.pick
              ? const Icon(Icons.chevron_right)
              : git == null
              ? null
              : const Icon(Icons.open_in_new, size: 18),
          onTap: onTap,
        ),
      ),
    );
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    final page = await model.repositoryTags(
      widget.repoUuid,
      branch: _branch,
      releasesOnly: _releasesOnly,
      search: _search,
      offset: offset,
      limit: model.cappedLimit(catalogPageSize),
    );
    return () {
      _rows = page.tags;
      _count = page.count;
    };
  }
}
