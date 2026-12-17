import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../locale/languages.dart';
import '../../navigation/pick.dart';
import '../../units/unit.dart';
import '../../units/unit_view.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import 'units_chrome.dart';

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

  @override
  int scopeOf(UnitsPage widget) => widget.scope;

  UnitQuery _query(AppModel model) => widget.pick ? _local : model.unitQuery;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final query = _query(model);
    final limit = model.cappedLimit(catalogPageSize);
    return CatalogPage(
      language: language,
      title: widget.pick
          ? localized(language, 'Выбор аппарата', 'Choose a unit')
          : localized(language, 'Аппараты', 'Units'),
      onBack: widget.pick ? () => givePick(context, null) : null,
      primaryAction: !widget.pick && model.signedIn
          ? CatalogButton(
              label: localized(language, 'Создать аппарат', 'Create unit'),
              icon: Icons.add,
              hint: 'catalog-create',
              primary: true,
              onPressed: () async {
                await context.push('/units/new');
                if (mounted) retune();
              },
            )
          : null,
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
      items: [
        for (final unit in _units)
          CatalogCard(
            key: ValueKey('unit:${unit.uuid}'),
            title: unit.name,
            detail: [
              unitVisibilityLabel(language, unit.visibility),
              if ((unit.currentTag ?? unit.tag ?? unit.branch).isNotEmpty)
                unit.currentTag ?? unit.tag ?? unit.branch,
            ].join(' · '),
            icon: 'assets/icons/sections/micro.svg',
            hint: 'unit',
            location: widget.pick ? null : '/units/${unit.uuid}',
            image: model.cachedIcon(unit.iconUuid),
            onTap: () => _open(unit.uuid),
          ),
      ],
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
      if (mounted) load();
    }
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    final target = model.target?.url;
    final page = await model.listUnits(
      offset: offset,
      limit: model.cappedLimit(catalogPageSize),
      query: _query(model),
      ioTypes: widget._nodeTypes,
    );
    if (model.target?.url != target) return null;
    unawaited(model.ensureIcons(page.units.map((unit) => unit.iconUuid)));
    return () {
      _units = page.units;
      _count = page.count;
    };
  }
}
