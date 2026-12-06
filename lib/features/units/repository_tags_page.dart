import 'package:flutter/material.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../hex_page.dart';
import '../paged_search.dart';
import '../line_input.dart';
import '../network/network_chrome.dart';
import '../registry/registry_chrome.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

/// Repository tags and their release status.
class RepositoryTagsPage extends StatefulWidget {
  const RepositoryTagsPage({
    required this.repoUuid,
    required this.branch,
    required this.pick,
    required this.scope,
    required this.path,
    super.key,
  });

  final String repoUuid;
  final String? branch;
  final bool pick;
  final String path;
  final int scope;

  @override
  State<RepositoryTagsPage> createState() => _RepositoryTagsPageState();
}

class _RepositoryTagsPageState extends State<RepositoryTagsPage>
    with PagedSearch<RepositoryTagsPage> {
  static const _head = 3;

  var _count = 0;
  var _search = '';
  var _releasesOnly = false;
  List<RepoTag> _rows = const [];

  Color get _color => widget.pick ? unitsColor : registryColor;

  @override
  int scopeOf(RepositoryTagsPage widget) => widget.scope;

  @override
  bool canLoad(AppModel model) => model.signedIn && widget.repoUuid.isNotEmpty;

  int _limit(AppModel model) =>
      model.cappedLimit(headPageLimit(widget.scope, head: _head));

  int _capacity() =>
      AppScope.of(context)
          .pageCapacity(headPageLimit(scaleTickMax, head: _head));

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final board = listBoard(
      tick: widget.scope,
      head: const ['query', 'releases', 'window'],
      ids: [for (final row in _rows) row.uuid],
      prefix: 'tag:',
      total: _count,
      wide: wide,
    );
    final limit = _limit(model);
    final slots = <HexSlot>[
      for (final slot in board.slots) _slot(slot, language, limit),
    ];
    appendError(
      slots,
      message: failure,
      open: failureOpen,
      language: language,
      wide: wide,
    );
    return HexPage(
      slots: slots,
      onTap: _tap,
      frame: (scene) => ScopeFrame(
        scope: widget.scope,
        canZoomIn: board.canZoomIn,
        path: widget.path,
        child: scene,
      ),
    );
  }

  HexSlot _slot(BoardSlot slot, String language, int limit) {
    final color = _color;
    switch (slot.id) {
      case 'back':
        return backSlot(language, q: slot.q, r: slot.r);
      case 'query':
        return HexSlot(
          id: 'query',
          title: localized(language, 'Поиск', 'Search'),
          color: color,
          q: slot.q,
          r: slot.r,
          body: _QueryCell(
            color: color,
            onSearch: (text) {
              _search = text;
              searchLater();
            },
          ),
        );
      case 'releases':
        return HexSlot(
          id: 'releases',
          title: _releasesOnly
              ? localized(language, 'С релизом', 'With release')
              : localized(language, 'Все версии', 'All versions'),
          color: color,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/status/flag.svg',
        );
      case 'window':
        return HexSlot(
          id: 'window',
          title: localized(language, 'Страница', 'Page'),
          color: color,
          busy: loading,
          q: slot.q,
          r: slot.r,
          body: UnitWindow(
            language: language,
            offset: offset,
            limit: limit,
            count: _count,
            capacity: _capacity(),
            onStep: _step,
          ),
        );
      default:
        if (!slot.id.startsWith('tag:')) {
          return HexSlot(
            id: slot.id,
            title: '',
            color: color,
            q: slot.q,
            r: slot.r,
          );
        }
        final tag = slot.id.substring(4);
        final row = _rows.firstWhere((row) => row.uuid == tag);
        final footer = row.hasRelease
            ? localized(language, 'Релиз', 'Release')
            : localized(language, 'Без релиза', 'No release');
        return HexSlot(
          id: slot.id,
          hint: 'tag',
          title: tailText(row.tag, 24),
          footer: footer,
          footerLeft: row.hasRelease ? row.assetCount.toString() : null,
          sideRight: (row.hasRelease ? row.releasePublishDatetime : null)
              ?.toIso8601String()
              .split('T')
              .first,
          color: color,
          tappable: widget.pick && !loading,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/objects/commit.svg',
        );
    }
  }

  void _tap(String id) {
    if (widget.pick && id.startsWith('tag:')) {
      if (loading) return;
      final row = _rows.firstWhere((row) => row.uuid == id.substring(4));
      givePick(context, row);
      return;
    }
    switch (id) {
      case 'back':
        if (widget.pick) {
          givePick(context, null);
        } else {
          popOrHome(context);
        }
      case 'error':
        setState(() => failureOpen = true);
      case 'releases':
        _releasesOnly = !_releasesOnly;
        retune();
    }
  }

  void _step(int direction) => step(
    direction,
    limit: _limit(AppScope.of(context)),
    count: _count,
    capacity: _capacity(),
  );

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    final page = await model.repositoryTags(
      widget.repoUuid,
      branch: widget.branch,
      releasesOnly: _releasesOnly,
      search: _search,
      offset: offset,
      limit: _limit(model),
    );
    return () {
      _rows = page.tags;
      _count = page.count;
    };
  }
}

class _QueryCell extends StatefulWidget {
  const _QueryCell({required this.onSearch, required this.color});

  final ValueChanged<String> onSearch;
  final Color color;

  @override
  State<_QueryCell> createState() => _QueryCellState();
}

class _QueryCellState extends State<_QueryCell> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    return LineInput(
      color: widget.color,
      controller: _controller,
      fieldKey: const ValueKey('tag-search'),
      hint: localized(language, 'Тег', 'Tag'),
      leading: 'assets/icons/actions/search.svg',
      onChanged: widget.onSearch,
    );
  }
}
