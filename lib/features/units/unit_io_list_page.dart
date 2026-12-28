import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'units_chrome.dart';

/// Nodes of one unit. With [pickOutput] only its outputs are listed, and a tap
/// hands the output to [AppModel.finishPick] instead of opening the node.
/// [anyNode] keeps both directions in that pick, for a dashboard panel.
class UnitIoListPage extends StatefulWidget {
  const UnitIoListPage({
    required this.uuid,
    required this.scope,
    this.pickOutput = false,
    this.anyNode = false,
    this.embedded = false,
    super.key,
  });

  final String uuid;
  final int scope;
  final bool pickOutput;
  final bool anyNode;
  final bool embedded;

  @override
  State<UnitIoListPage> createState() => _UnitIoListPageState();
}

class _UnitIoListPageState extends State<UnitIoListPage>
    with PagedSearch<UnitIoListPage> {
  static const _directions = {'Input', 'Output'};

  final _types = {..._directions};
  List<UnitIo> _ios = const [];
  var _count = 0;
  var _query = '';

  bool get _outputsOnly => widget.pickOutput && !widget.anyNode;

  @override
  int scopeOf(UnitIoListPage widget) => widget.scope;

  @override
  void didUpdateWidget(UnitIoListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid == oldWidget.uuid &&
        widget.pickOutput == oldWidget.pickOutput &&
        widget.anyNode == oldWidget.anyNode) {
      return;
    }
    _query = '';
    _types
      ..clear()
      ..addAll(_directions);
    _ios = const [];
    _count = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) retune();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final limit = model.cappedLimit(catalogPageSize);
    final title = localized(language, 'Входы и выходы', 'Inputs and outputs');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (failure case final error?)
          CatalogError(language: language, error: error, retry: load),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (_count > 0 ||
            _query.isNotEmpty ||
            _types.length < _directions.length)
          CatalogToolbar(
            search: CatalogSearchField(
              label: localized(language, 'Поиск по топику', 'Search by topic'),
              value: _query,
              onChanged: (value) {
                _query = value;
                searchLater();
              },
            ),
            controls: [
              if (!_outputsOnly)
                for (final (type, label) in [
                  ('Input', localized(language, 'Входы', 'Inputs')),
                  ('Output', localized(language, 'Выходы', 'Outputs')),
                ])
                  CatalogButton(
                    label: label,
                    hint: 'io-direction',
                    selected: _types.contains(type),
                    icon: _types.contains(type)
                        ? Icons.check
                        : Icons.circle_outlined,
                    onPressed: () {
                      if (!_types.remove(type)) _types.add(type);
                      retune();
                    },
                  ),
            ],
            pagination: _count > limit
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
        if (!loading && failure == null && _ios.isEmpty)
          Text(
            _outputsOnly && _query.isEmpty
                ? localized(language, 'Нет выходов', 'No outputs')
                : localized(language, 'Ничего не найдено', 'No results found'),
          ),
        for (final io in _ios) WorkspaceSurface(child: _row(io, model)),
      ],
    );
    if (widget.embedded) return content;
    return WorkspacePage(
      title: title,
      onBack: () => popOrHome(context),
      child: content,
    );
  }

  Widget _row(UnitIo io, AppModel model) {
    final language = model.vault.language;
    final type = unitIoTypeLabel(language, io.type);
    final visibility = unitVisibilityLabel(language, io.visibility);
    final tone = WorkspaceStatusTone.fromVisibility(io.visibility);
    void open() {
      if (widget.pickOutput) {
        _chooseOutput(io.uuid);
      } else {
        context.push('/units/${widget.uuid}/io/${io.uuid}');
      }
    }

    final topic = HintTarget(
      id: 'unit-io',
      title: io.topic,
      color: unitIoTone(io.input),
      child: Semantics(
        label: io.topic,
        value: model.federationApiAvailable ? type : '$type · $visibility',
        button: true,
        onTap: open,
        excludeSemantics: true,
        child: ListTile(
          key: ValueKey('io:${io.uuid}'),
          leading: SvgPicture.asset(
            unitIoIcon(io.input),
            width: 24,
            colorFilter: ColorFilter.mode(
              unitIoTone(io.input),
              BlendMode.srcIn,
            ),
          ),
          title: Text(io.topic),
          subtitle: model.federationApiAvailable
              ? Text(type)
              : Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '$type · '),
                      TextSpan(
                        text: visibility,
                        style: TextStyle(color: tone.color),
                      ),
                    ],
                  ),
                ),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: open,
        ),
      ),
    );
    if (widget.pickOutput ||
        !model.dataPipeEnabled ||
        !unitOwnedBy(io.creatorUuid, model.target?.userUuid)) {
      return topic;
    }
    return LayoutBuilder(
      builder: (context, bounds) => Row(
        children: [
          Expanded(child: topic),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: CatalogButton(
              label: 'DataPipe',
              icon: Icons.storage_outlined,
              iconOnly: bounds.maxWidth < 355,
              hint: 'topic-datapipe',
              selected: io.pipeActive,
              selectedColor: unitPipeColor,
              onPressed: () async {
                await context.push(
                  '/units/${widget.uuid}/io/${io.uuid}?view=pipe',
                );
                if (mounted) await load();
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Gives the node to the screen that asked and closes this screen and the
  /// unit search under it. Opened without a pick, it just steps back.
  void _chooseOutput(String uuid) {
    final model = AppScope.of(context);
    final router = GoRouter.of(context);
    if (!model.pickOpen) {
      popOrHome(context);
      return;
    }
    model.finishPick(uuid);
    for (var step = 0; step < 2 && router.canPop(); step++) {
      router.pop();
    }
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    if (!_outputsOnly && _types.isEmpty) {
      return () {
        _ios = const [];
        _count = 0;
      };
    }
    final limit = model.cappedLimit(catalogPageSize);
    final types = _outputsOnly
        ? const ['Output']
        : _types.length == _directions.length
        ? null
        : _types.toList();
    final query = _query.trim();
    final page = query.isEmpty
        ? await model.listIos(
            offset: offset,
            limit: limit,
            unitUuid: widget.uuid,
            types: types,
          )
        : await model.searchIos(
            offset: offset,
            limit: limit,
            search: query,
            unitUuid: widget.uuid,
            types: types,
          );
    return () {
      _ios = page.ios;
      _count = page.count;
    };
  }
}
