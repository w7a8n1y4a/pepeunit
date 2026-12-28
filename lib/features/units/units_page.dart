import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../../navigation/pick.dart';
import '../../units/unit.dart';
import '../../units/unit_overview.dart';
import '../../units/unit_view.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'unit_connection.dart';
import 'units_chrome.dart';
import 'units_overview.dart';

/// The unit catalog also serves as a picker for units and their nodes.
class UnitsPage extends StatefulWidget {
  const UnitsPage({
    required this.scope,
    this.pick = false,
    this.outputsOnly = false,
    this.anyNode = false,
    super.key,
  });

  final int scope;
  final bool pick;
  final bool outputsOnly;
  final bool anyNode;

  List<String>? get _nodeTypes {
    if (outputsOnly) return const ['Output'];
    if (anyNode) return const ['Input', 'Output'];
    return null;
  }

  @override
  State<UnitsPage> createState() => _UnitsPageState();
}

class _UnitsPageState extends State<UnitsPage> with PagedSearch<UnitsPage> {
  List<Unit> _units = const [];
  var _count = 0;
  final _local = UnitQuery();
  (String?, String?, String?)? _session;
  UnitOverview? _overview;
  bool _overviewLoading = false;
  String? _overviewFailure;
  int _overviewRequest = 0;
  Timer? _refresh;
  int get _pageSize => widget.pick ? catalogPageSize : 15;

  @override
  int scopeOf(UnitsPage widget) => widget.scope;

  UnitQuery _query(AppModel model) => widget.pick ? _local : model.unitQuery;

  (String?, String?, String?) _scope(AppModel model) {
    final target = model.target;
    return (target?.url, target?.userUuid, target?.token);
  }

  @override
  void initState() {
    super.initState();
    if (!widget.pick) {
      _refresh = Timer.periodic(const Duration(minutes: 1), (_) {
        if (ModalRoute.isCurrentOf(context) == false ||
            WidgetsBinding.instance.lifecycleState !=
                AppLifecycleState.resumed ||
            !AppScope.of(context).signedIn) {
          return;
        }
        if (!loading) unawaited(load());
        unawaited(_loadOverview());
      });
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final scope = _scope(model);
    if (_session == scope) return;
    final reloadList = _session != null;
    _session = scope;
    _overview = null;
    _overviewFailure = null;
    _overviewLoading = false;
    _overviewRequest++;
    _units = const [];
    _count = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _session != scope) return;
      if (!widget.pick && model.signedIn) unawaited(_loadOverview());
      if (reloadList) retune();
    });
  }

  Future<void> _loadOverview() async {
    final model = AppScope.of(context);
    if (!model.signedIn || _overviewLoading) return;
    final request = ++_overviewRequest;
    setState(() {
      _overviewLoading = true;
      _overviewFailure = null;
    });
    try {
      final overview = await model.unitOverview();
      if (!mounted || request != _overviewRequest) return;
      setState(() => _overview = overview);
    } catch (error) {
      if (!mounted || request != _overviewRequest) return;
      setState(() => _overviewFailure = '$error');
    } finally {
      if (mounted && request == _overviewRequest) {
        setState(() => _overviewLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final query = _query(model);
    final ownerFilters = !model.federationApiAvailable || query.owner == 'mine';
    final limit = model.cappedLimit(_pageSize);
    final catalog = CatalogPage(
      language: language,
      title: widget.pick
          ? localized(language, 'Выбор аппарата', 'Choose a unit')
          : localized(language, 'Аппараты', 'Units'),
      onBack: widget.pick ? () => givePick(context, null) : null,
      embedded: !widget.pick,
      search: CatalogSearchField(
        label: localized(language, 'Поиск по названию', 'Search by name'),
        value: query.text,
        fieldKey: const ValueKey('unit-search'),
        onChanged: (text) {
          if (widget.pick) {
            query.text = text;
          } else {
            model.setUnitSearch(text);
          }
          searchLater();
        },
      ),
      filters: [
        CatalogFilterGroup(
          label: localized(language, 'Владелец', 'Owner'),
          choices: [
            for (final owner in const ['mine', 'all'])
              (
                label: unitOwnerLabel(language, owner),
                selected: query.owner == owner,
                onTap: () {
                  final changed = widget.pick
                      ? query.setOwner(owner)
                      : model.setUnitOwner(owner);
                  if (changed) retune();
                },
              ),
          ],
        ),
        if (!model.federationApiAvailable)
          CatalogFilterGroup(
            label: localized(language, 'Видимость', 'Visibility'),
            choices: [
              for (final visibility in unitVisibilities)
                (
                  label: unitVisibilityLabel(language, visibility),
                  selected: query.visibility.contains(visibility),
                  onTap: () {
                    final changed = widget.pick
                        ? query.toggleVisibility(visibility)
                        : model.toggleUnitVisibility(visibility);
                    if (changed) retune();
                  },
                ),
            ],
          ),
        if (ownerFilters)
          CatalogFilterGroup(
            label: localized(language, 'Автообновление', 'Auto-update'),
            choices: [
              for (final auto in const ['on', 'off'])
                (
                  label: unitAutoLabel(language, auto),
                  selected: query.autos.contains(auto),
                  onTap: () {
                    final changed = widget.pick
                        ? query.toggleAuto(auto)
                        : model.toggleUnitAuto(auto);
                    if (changed) retune();
                  },
                ),
            ],
          ),
        if (!widget.pick && ownerFilters)
          CatalogFilterGroup(
            label: localized(language, 'Состояние', 'Status'),
            choices: [
              for (final state in [null, ...UnitStatus.values])
                (
                  label: state == null
                      ? localized(language, 'Все состояния', 'All statuses')
                      : unitStatusLabel(state, language),
                  selected: query.status == state,
                  onTap: () {
                    if (model.setUnitStatus(state)) retune();
                  },
                ),
            ],
          ),
        CatalogSort(
          language: language,
          order: query.order,
          labelOf: (value) => unitOrderLabel(language, value),
          onChanged: (value) {
            final changed = widget.pick
                ? query.setOrder(value)
                : model.setUnitOrder(value);
            if (changed) retune();
          },
        ),
      ],
      pagination: CatalogPagination(
        language: language,
        offset: offset,
        limit: limit,
        count: _count,
        busy: loading,
        onStep: (direction) =>
            step(direction, limit: limit, count: _count, capacity: limit),
      ),
      busy: loading,
      failure: failure,
      retry: load,
      results: !widget.pick && _units.isNotEmpty
          ? UnitResults(units: _units, model: model, onOpen: _open)
          : null,
      items: [
        if (widget.pick)
          for (final unit in _units)
            CatalogCard(
              key: ValueKey('unit:${unit.uuid}'),
              title: unit.name,
              detail: [
                if (!model.federationApiAvailable)
                  unitVisibilityLabel(language, unit.visibility),
                if ((unit.currentTag ?? unit.tag ?? unit.branch).isNotEmpty)
                  unit.currentTag ?? unit.tag ?? unit.branch,
              ].join(' · '),
              detailColor: WorkspaceStatusTone.fromVisibility(unit.visibility)
                  .color,
              icon: 'assets/icons/sections/micro.svg',
              hint: 'unit',
              image: model.cachedIcon(unit.iconUuid),
              onTap: () => _open(unit.uuid),
            ),
      ],
    );
    if (widget.pick) return catalog;
    CatalogButton connect({bool compact = false}) => CatalogButton(
      label: localized(language, 'Связать топики', 'Connect topics'),
      icon: Icons.link,
      hint: 'connect-topics',
      iconOnly: compact,
      onPressed: () => showUnitConnection(context),
    );
    CatalogButton refresh({bool compact = false}) => CatalogButton(
      label: localized(language, 'Обновить сводку', 'Refresh overview'),
      icon: Icons.refresh,
      hint: 'refresh-unit-overview',
      iconOnly: compact,
      busy: _overviewLoading,
      onPressed: _overviewLoading ? null : _loadOverview,
    );
    CatalogButton create({bool compact = false}) => CatalogButton(
      label: localized(language, 'Создать аппарат', 'Create unit'),
      icon: Icons.add,
      hint: 'catalog-create',
      iconOnly: compact,
      primary: true,
      onPressed: () async {
        await context.push('/units/new');
        if (!mounted) return;
        retune();
        unawaited(_loadOverview());
      },
    );
    final signedIn = model.signedIn;
    return WorkspacePage(
      title: localized(language, 'Аппараты', 'Units'),
      preferActionWidth: true,
      actions: [
        if (signedIn) ...[connect(), refresh()],
      ],
      primaryAction: signedIn ? create() : null,
      compactActions: signedIn
          ? [
              connect(compact: true),
              refresh(compact: true),
              create(compact: true),
            ]
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          if (signedIn)
            UnitsOverview(
              language: language,
              overview: _overview,
              loading: _overviewLoading,
              failure: _overviewFailure,
              onRefresh: _loadOverview,
            ),
          catalog,
        ],
      ),
    );
  }

  Future<void> _open(String uuid) async {
    if (widget.pick && (widget.outputsOnly || widget.anyNode)) {
      final kind = widget.anyNode ? '&nodes=1' : '';
      context.push(
        '/units/outputs?unit=${Uri.encodeQueryComponent(uuid)}$kind',
      );
    } else if (widget.pick) {
      givePick(context, uuid);
    } else {
      await context.push('/units/$uuid');
      if (!mounted) return;
      unawaited(load());
      unawaited(_loadOverview());
    }
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    final scope = _scope(model);
    final page = await model.listUnits(
      offset: offset,
      limit: model.cappedLimit(_pageSize),
      query: _query(model),
      ioTypes: widget._nodeTypes,
    );
    if (_scope(model) != scope) return null;
    unawaited(model.ensureIcons(page.units.map((unit) => unit.iconUuid)));
    return () {
      _units = page.units;
      _count = page.count;
    };
  }
}
