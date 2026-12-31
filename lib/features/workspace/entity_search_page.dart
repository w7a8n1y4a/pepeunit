import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../dashboards/dashboard_thumbnail.dart';
import '../units/units_chrome.dart';
import 'catalog_page.dart';
import 'workspace_page.dart';

enum _EntityKind {
  units('Аппараты', 'Units', 'sections/micro.svg'),
  nodes('Входы и выходы', 'Inputs and outputs', 'objects/io.svg'),
  repositories('Репозитории', 'Repositories', 'objects/repo.svg'),
  users('Пользователи', 'Users', 'sections/account.svg'),
  dashboards('Панели', 'Dashboards', 'sections/panel.svg'),
  instances('Инстансы', 'Instances', 'objects/instance.svg');

  const _EntityKind(this.ru, this.en, this.icon);

  final String ru;
  final String en;
  final String icon;

  String title(String language) => localized(language, ru, en);
  String get asset => 'assets/icons/$icon';
}

typedef _Hit = ({
  String title,
  String path,
  String? detail,
  Color? detailColor,
  String? icon,
  Uint8List? Function()? image,
  List<DashboardPreviewTile>? dashboardPreview,
});

typedef _Results = ({
  _EntityKind kind,
  List<_Hit> hits,
  int count,
  String? failure,
});

_Hit _hit(
  String title,
  String path, {
  String? detail,
  Color? detailColor,
  String? icon,
  Uint8List? Function()? image,
  List<DashboardPreviewTile>? dashboardPreview,
}) => (
  title: title,
  path: path,
  detail: detail,
  detailColor: detailColor,
  icon: icon,
  image: image,
  dashboardPreview: dashboardPreview,
);

class EntitySearchPage extends StatefulWidget {
  const EntitySearchPage({super.key});

  @override
  State<EntitySearchPage> createState() => _EntitySearchPageState();
}

class _EntitySearchPageState extends State<EntitySearchPage> {
  static const _previewLimit = CatalogGrid.maxCompactColumns;
  final _query = TextEditingController();
  Timer? _timer;
  _EntityKind? _kind;
  Future<List<_Results>>? _search;
  (String?, String?, int, bool, bool)? _session;
  var _offset = 0;
  var _pending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final target = model.target;
    final next = (
      target?.url,
      target?.token,
      model.pageLimit,
      model.dataPipeEnabled,
      model.federationDisabled,
    );
    if (_session == next) return;
    _session = next;
    _offset = 0;
    if (!_availableKinds(model).contains(_kind)) _kind = null;
    _run(model);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    super.dispose();
  }

  List<_EntityKind> _availableKinds(AppModel model) {
    if (!model.vault.hasKey) return const [];
    return [
      if (model.signedIn) ...[
        _EntityKind.units,
        _EntityKind.nodes,
        _EntityKind.repositories,
        _EntityKind.users,
        if (model.dataPipeEnabled) _EntityKind.dashboards,
      ],
      _EntityKind.instances,
    ];
  }

  void _edit(AppModel model) {
    _timer?.cancel();
    setState(() {
      _offset = 0;
      _search = null;
      _pending = _query.text.trim().isNotEmpty;
    });
    if (!_pending) return;
    _timer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _run(model));
    });
  }

  void _run(AppModel model) {
    _timer?.cancel();
    _pending = false;
    final text = _query.text.trim();
    if (text.isEmpty) {
      _search = null;
      return;
    }
    final kind = _kind;
    final limit = model.cappedLimit(
      kind == null ? _previewLimit : catalogPageSize,
    );
    _search = Future.wait([
      for (final entity in _availableKinds(model))
        if (entity != _EntityKind.instances && (kind == null || kind == entity))
          _remoteResults(model, entity, text, _offset, limit),
    ]);
  }

  void _filter(AppModel model, _EntityKind? kind) {
    if (_kind == kind) return;
    setState(() {
      _kind = kind;
      _offset = 0;
      _run(model);
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    if (!model.vault.hasKey) return const SizedBox.shrink();
    final language = model.vault.language;
    final text = _query.text.trim();
    final selected = _kind;
    final local =
        text.isNotEmpty &&
            (selected == null || selected == _EntityKind.instances)
        ? _instanceResults(
            model,
            text,
            _offset,
            selected == null ? _previewLimit : catalogPageSize,
          )
        : null;

    return WorkspacePage(
      title: localized(language, 'Глобальный поиск', 'Global search'),
      onBack: () => popOrHome(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: WorkspaceSurface(
                child: TextField(
                  key: const ValueKey('entity-search-field'),
                  controller: _query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => _edit(model),
                  onSubmitted: (_) => setState(() => _run(model)),
                  decoration: InputDecoration(
                    hintText: localized(
                      language,
                      'Название, адрес или тема',
                      'Name, address or topic',
                    ),
                    prefixIcon: const Icon(Icons.search, size: 20),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : _ClearSearchButton(
                            language: language,
                            onTap: () {
                              _query.clear();
                              _edit(model);
                            },
                          ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: localized(language, 'Все', 'All'),
                icon: Icons.search,
                hint: 'search-filter',
                selected: selected == null,
                onPressed: () => _filter(model, null),
              ),
              for (final kind in _availableKinds(model))
                CatalogButton(
                  label: kind.title(language),
                  icon: _kindIcon(kind),
                  hint: 'search-filter',
                  selected: selected == kind,
                  onPressed: () => _filter(model, kind),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (text.isEmpty)
            Text(
              model.signedIn
                  ? localized(
                      language,
                      'Введите запрос для поиска по текущему инстансу.',
                      'Enter a query to search the current instance.',
                    )
                  : localized(
                      language,
                      'Введите адрес для поиска по известным инстансам.',
                      'Enter an address to search known instances.',
                    ),
              style: const TextStyle(color: workspaceSecondary),
            )
          else
            FutureBuilder<List<_Results>>(
              future: _search,
              builder: (context, snapshot) {
                final busy =
                    (_pending ||
                        snapshot.connectionState == ConnectionState.waiting) &&
                    selected != _EntityKind.instances &&
                    model.signedIn;
                final remote = snapshot.connectionState == ConnectionState.done
                    ? snapshot.data ?? const <_Results>[]
                    : const <_Results>[];
                final groups = [...remote, ?local];
                final limit = selected == _EntityKind.instances
                    ? catalogPageSize
                    : model.cappedLimit(catalogPageSize);
                final group = selected == null
                    ? null
                    : groups.firstOrNull ??
                          (_offset > 0 ? snapshot.data?.firstOrNull : null);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (group != null && (group.count > limit || _offset > 0))
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: CatalogPagination(
                          language: language,
                          offset: _offset,
                          limit: limit,
                          count: group.count,
                          busy: busy,
                          onStep: (direction) {
                            setState(() {
                              _offset += direction * limit;
                              _run(model);
                            });
                          },
                        ),
                      ),
                    if (busy) const LinearProgressIndicator(minHeight: 2),
                    for (final results in groups)
                      if (results.hits.isNotEmpty || results.failure != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: _resultGroup(model, results, selected),
                        ),
                    if (!busy &&
                        groups.every(
                          (result) =>
                              result.hits.isEmpty && result.failure == null,
                        ))
                      WorkspaceSurface(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          localized(
                            language,
                            'Ничего не найдено',
                            'No results found',
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _resultGroup(AppModel model, _Results group, _EntityKind? selected) {
    final language = model.vault.language;
    final title = group.kind.title(language);
    final failure = group.failure;
    if (failure != null) {
      return WorkspaceSurface(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Text('$title\n${describeFailure(failure, language)}'),
            ),
            CatalogButton(
              label: localized(language, 'Повторить', 'Retry'),
              icon: Icons.refresh,
              hint: 'search-retry',
              onPressed: () => setState(() => _run(model)),
            ),
          ],
        ),
      );
    }
    if (selected != null) return _resultCards(group.kind, group.hits);
    return LayoutBuilder(
      builder: (context, constraints) {
        final capacity = CatalogGrid.compactColumns(constraints.maxWidth)
            .clamp(4, _previewLimit)
            .toInt();
        final visible = group.hits.take(capacity).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      '$title  ${group.count}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                if (group.count > visible.length)
                  HintTarget(
                    id: 'search-filter',
                    title: title,
                    color: hexMuted,
                    child: TextButton(
                      onPressed: () => _filter(model, group.kind),
                      child: Text(
                        localized(language, 'Показать все', 'Show all'),
                      ),
                    ),
                  ),
              ],
            ),
            _resultCards(group.kind, visible),
          ],
        );
      },
    );
  }

  Widget _resultCards(_EntityKind kind, List<_Hit> hits) => CatalogGrid(
    compact: true,
    items: [
      for (final hit in hits)
        CatalogCard(
          key: ValueKey(hit.path),
          title: hit.title,
          detail: hit.detail,
          detailColor: hit.detailColor,
          image: hit.image?.call(),
          icon: hit.icon ?? kind.asset,
          artwork: switch (hit.dashboardPreview) {
            final preview? => DashboardThumbnail(tiles: preview),
            null => null,
          },
          artworkAspectRatio: hit.dashboardPreview == null
              ? 1
              : DashboardThumbnail.aspectRatio,
          hint: 'search-result',
          location: hit.path,
          onTap: () async {
            await context.push(hit.path);
            if (mounted && kind == _EntityKind.dashboards) {
              setState(() => _run(AppScope.of(context)));
            }
          },
        ),
    ],
  );
}

class _ClearSearchButton extends StatelessWidget {
  const _ClearSearchButton({required this.language, required this.onTap});

  final String language;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = localized(language, 'Очистить запрос', 'Clear the query');
    return HintTarget(
      id: 'search-clear',
      title: label,
      color: hexMuted,
      child: IconButton(
        tooltip: label,
        icon: const Icon(Icons.clear, size: 20),
        onPressed: onTap,
      ),
    );
  }
}

IconData _kindIcon(_EntityKind kind) => switch (kind) {
  _EntityKind.units => Icons.memory,
  _EntityKind.nodes => Icons.cable,
  _EntityKind.repositories => Icons.source_outlined,
  _EntityKind.users => Icons.people_outline,
  _EntityKind.dashboards => Icons.dashboard_outlined,
  _EntityKind.instances => Icons.dns_outlined,
};

_Results _instanceResults(AppModel model, String query, int offset, int limit) {
  final terms = query.toLowerCase().split(RegExp(r'\s+'));
  final hits = [
    if (!model.federationDisabled)
      for (final peer in model.directoryPeers(query))
        _hit(
          peer.label,
          '/peers/view/${peer.uuid}',
          detail: peer.keyHash,
          image: () => peer.image,
        ),
    for (final url in model.visibleInstances(searched: false))
      if ((!model.federationApiAvailable ||
              model.federationDisabled ||
              url == model.target?.url ||
              !model.peers.containsKey(url)) &&
          terms.every(url.toLowerCase().contains))
        _hit(
          instanceHost(url),
          Uri(
            path: '/peers/instance',
            queryParameters: {'url': url},
          ).toString(),
          detail: originOf(url),
          image: () => model.iconOf(url),
        ),
  ];
  return (
    kind: _EntityKind.instances,
    hits: hits.skip(offset).take(limit).toList(),
    count: hits.length,
    failure: null,
  );
}

Future<_Results> _remoteResults(
  AppModel model,
  _EntityKind kind,
  String text,
  int offset,
  int limit,
) async {
  final language = model.vault.language;
  final instance = model.target?.url;
  final icons = <String?>[];
  try {
    final ({int count, List<_Hit> hits}) result;
    switch (kind) {
      case _EntityKind.units:
        final page = await model.listUnits(
          offset: offset,
          limit: limit,
          query: UnitQuery()
            ..text = text
            ..owner = 'all',
        );
        icons.addAll(page.units.map((unit) => unit.iconUuid));
        result = (
          count: page.count,
          hits: [
            for (final unit in page.units)
              _hit(
                unit.name,
                '/units/${Uri.encodeComponent(unit.uuid)}',
                detail: model.federationApiAvailable
                    ? null
                    : unitVisibilityLabel(language, unit.visibility),
                detailColor: WorkspaceStatusTone.fromVisibility(unit.visibility)
                    .color,
                image: () => model.cachedIcon(unit.iconUuid),
              ),
          ],
        );
      case _EntityKind.nodes:
        final page = await model.searchIos(
          offset: offset,
          limit: limit,
          search: text,
        );
        result = (
          count: page.count,
          hits: [
            for (final node in page.ios)
              if (node.unitUuid.isNotEmpty)
                _hit(
                  node.topic.isEmpty ? node.uuid : node.topic,
                  '/units/${Uri.encodeComponent(node.unitUuid)}/io/'
                  '${Uri.encodeComponent(node.uuid)}',
                  detail: node.input
                      ? localized(language, 'Вход', 'Input')
                      : localized(language, 'Выход', 'Output'),
                  icon: unitIoIcon(node.input),
                ),
          ],
        );
      case _EntityKind.repositories:
        final page = await model.listRepos(
          offset: offset,
          limit: limit,
          search: text,
        );
        icons.addAll(page.repos.map((repo) => repo.iconUuid));
        result = (
          count: page.count,
          hits: [
            for (final repo in page.repos)
              _hit(
                switch (repo.manifest?.name) {
                  final name? when name.isNotEmpty => name,
                  _ => repoCaption(
                    Uri.tryParse(repo.repositoryUrl)?.pathSegments.lastOrNull ??
                        repo.repositoryUrl,
                    maxLength: null,
                  ),
                },
                '/registry/repo/${Uri.encodeComponent(repo.uuid)}',
                detail: [
                  repoAccessLabel(language, repo.public),
                  pieceCount(language, repo.childUnitCount),
                ].join(' · '),
                detailColor: WorkspaceStatusTone.fromVisibility(
                  repo.public ? 'Public' : 'Private',
                ).color,
                image: () => model.cachedIcon(repo.iconUuid),
              ),
          ],
        );
      case _EntityKind.users:
        final page = await model.listUsers(
          offset: offset,
          limit: limit,
          search: text,
        );
        icons.addAll(page.users.map((user) => user.iconUuid));
        result = (
          count: page.count,
          hits: [
            for (final user in page.users)
              _hit(
                user.login ?? user.uuid,
                Uri(
                  path: '/peers/users/member',
                  queryParameters: {'uuid': user.uuid},
                ).toString(),
                detail: roleLabel(language, user.role),
                image: () => model.cachedIcon(user.iconUuid),
              ),
          ],
        );
      case _EntityKind.dashboards:
        final page = await model.listDashboards(
          offset: offset,
          limit: limit,
          search: text,
        );
        result = (
          count: page.count,
          hits: [
            for (final dashboard in page.dashboards)
              _hit(
                dashboard.name,
                '/dashboards/${Uri.encodeComponent(dashboard.uuid)}',
                dashboardPreview: dashboard.preview,
              ),
          ],
        );
      case _EntityKind.instances:
        return _instanceResults(model, text, offset, limit);
    }
    if (icons.isNotEmpty && model.target?.url == instance) {
      unawaited(model.ensureIcons(icons));
    }
    return (kind: kind, hits: result.hits, count: result.count, failure: null);
  } catch (error) {
    return (kind: kind, hits: const <_Hit>[], count: 0, failure: '$error');
  }
}
