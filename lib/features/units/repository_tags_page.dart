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
    super.key,
  });

  final String repoUuid;
  final String? branch;
  final List<String> branches;
  final bool pick;
  final String path;
  final int scope;
  final bool embedded;

  @override
  State<RepositoryTagsPage> createState() => _RepositoryTagsPageState();
}

class _RepositoryTagsPageState extends State<RepositoryTagsPage>
    with PagedSearch<RepositoryTagsPage> {
  var _count = 0;
  var _search = '';
  var _releasesOnly = false;
  late String? _branch = widget.branch;
  List<RepoTag> _rows = const [];

  @override
  int scopeOf(RepositoryTagsPage widget) => widget.scope;

  @override
  bool canLoad(AppModel model) => model.signedIn && widget.repoUuid.isNotEmpty;

  @override
  void didUpdateWidget(RepositoryTagsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.branch == oldWidget.branch) return;
    _branch = widget.branch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) retune();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final limit = model.cappedLimit(catalogPageSize);
    final branches = {...widget.branches, ?_branch}.toList();
    final branchLabel = localized(language, 'Ветка', 'Branch');
    final title = localized(language, 'Версии', 'Versions');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        CatalogToolbar(
          search: CatalogSearchField(
            label: localized(language, 'Поиск по тегу', 'Search by tag'),
            fieldKey: const ValueKey('tag-search'),
            value: _search,
            onChanged: (text) {
              _search = text;
              searchLater();
            },
          ),
          controls: [
            if (widget.branches.isNotEmpty)
              WorkspaceSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: DropdownButton<String>(
                  value: _branch ?? '',
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  selectedItemBuilder: (context) => [
                    Center(
                      child: Text(
                        localized(language, 'Все ветки', 'All branches'),
                      ),
                    ),
                    for (final branch in branches)
                      Center(child: Text(tailText(branch, 24))),
                  ],
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        localized(language, 'Все ветки', 'All branches'),
                      ),
                    ),
                    for (final branch in branches)
                      DropdownMenuItem(
                        value: branch,
                        child: Text(tailText(branch, 32)),
                      ),
                  ],
                  onChanged: (value) {
                    _branch = value == '' ? null : value;
                    retune();
                  },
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
          ],
          pagination: _count > 0
              ? CatalogPagination(
                  language: language,
                  offset: offset,
                  limit: limit,
                  count: _count,
                  busy: loading,
                  onStep: (direction) => step(
                    direction,
                    limit: limit,
                    count: _count,
                    capacity: limit,
                  ),
                )
              : null,
        ),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (failure case final error?)
          CatalogError(language: language, error: error, retry: load),
        if (_rows.isNotEmpty)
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
    final onTap = widget.pick && !loading ? () => givePick(context, row) : null;
    return HintTarget(
      id: 'tag',
      title: row.tag,
      color: hexMuted,
      child: Semantics(
        label: row.tag,
        value: metadata,
        button: widget.pick,
        excludeSemantics: true,
        onTap: onTap,
        child: ListTile(
          leading: Icon(
            row.hasRelease ? Icons.new_releases_outlined : Icons.label_outline,
            color: row.hasRelease ? addColor : hexMuted,
          ),
          title: Text(row.tag),
          subtitle: Text(metadata),
          trailing: widget.pick ? const Icon(Icons.chevron_right) : null,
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
