import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../hex_page.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'unit_connection.dart';
import 'unit_io_links.dart';
import 'units_chrome.dart';

class UnitLinksPage extends StatefulWidget {
  const UnitLinksPage({
    required this.unitUuid,
    required this.uuid,
    this.embedded = false,
    this.onCountChanged,
    this.topic,
    super.key,
  });

  final String unitUuid;
  final String uuid;
  final UnitIo? topic;

  final bool embedded;
  final ValueChanged<int>? onCountChanged;

  @override
  State<UnitLinksPage> createState() => _UnitLinksPageState();
}

class _UnitLinksPageState extends State<UnitLinksPage> {
  late UnitIo? _topic = widget.topic;
  List<UnitLink> _links = const [];
  String? _failure;
  var _open = false;
  var _loading = true;
  var _adding = false;
  var _loadRequest = 0;

  /// Remote endpoint of the link being deleted.
  String? _deleting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    if (widget.embedded) return _content(language);
    final wide = hexWide(MediaQuery.sizeOf(context));
    final ids = [
      if (_topic != null) 'add',
      for (final link in _links) 'link:${link.io.uuid}',
    ];
    final placed = cardBoard(ids, wide: wide);
    final remoteColor = unitIoTone(_topic?.input == false);
    final mixed = Color.lerp(unitsColor, remoteColor, 0.5)!;
    final slots = <HexSlot>[
      for (final slot in placed)
        if (slot.id == 'back')
          backSlot(language, q: slot.q, r: slot.r)
        else if (slot.id == 'add')
          HexSlot(
            id: 'add',
            title: localized(language, 'Добавить', 'Add'),
            color: unitLinkColor,
            busy: _loading || _adding,
            q: slot.q,
            r: slot.r,
            icon: 'assets/icons/actions/plus.svg',
          )
        else
          _linkSlot(slot, mixed),
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: _tap);
  }

  Widget _content(String language) {
    final busy = _loading || _adding || _deleting != null;
    final input = _topic?.input == true;
    return Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failure case final failure?)
          CatalogError(language: language, error: failure, retry: _load),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_topic != null)
          DetailSection(
            title: input
                ? localized(language, 'Связи входа', 'Input links')
                : localized(language, 'Связи выхода', 'Output links'),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: CatalogButton(
                label: input
                    ? localized(
                        language,
                        'Подключить выход',
                        'Connect an output',
                      )
                    : localized(
                        language,
                        'Подключить к входу',
                        'Connect to an input',
                      ),
                icon: Icons.add,
                hint: 'topic-link-add',
                primary: true,
                onPressed: _adding || _deleting != null ? null : _add,
              ),
            ),
          ),
        if (!_loading && _failure == null && _links.isEmpty)
          Text(
            input
                ? localized(
                    language,
                    'Подключённых выходов нет',
                    'No connected outputs',
                  )
                : localized(
                    language,
                    'Подключённых входов нет',
                    'No connected inputs',
                  ),
          ),
        for (final link in _links)
          WorkspaceSurface(
            child: ListTile(
              title: Text(link.unitName),
              subtitle: Text(link.io.topic),
              trailing: CatalogButton(
                label: localized(language, 'Удалить связь', 'Remove link'),
                icon: Icons.link_off,
                hint: 'topic-link-remove',
                iconOnly: true,
                primary: true,
                danger: true,
                busy: _deleting == link.io.uuid,
                onPressed: busy ? null : () => _delete(link),
              ),
            ),
          ),
      ],
    );
  }

  /// The linked unit name above, its topic below, the borders of both colors.
  HexSlot _linkSlot(BoardSlot slot, Color mixed) {
    final link = _find(slot.id);
    return HexSlot(
      id: slot.id,
      title: link?.unitName ?? '',
      footer: link?.io.topic,
      color: mixed,
      rim: unitLinkRim(),
      busy: link != null && link.io.uuid == _deleting,
      q: slot.q,
      r: slot.r,
      icon: 'assets/icons/sections/micro.svg',
    );
  }

  UnitLink? _find(String id) {
    final uuid = id.startsWith('link:') ? id.substring(5) : id;
    for (final link in _links) {
      if (link.io.uuid == uuid) return link;
    }
    return null;
  }

  Future<void> _tap(String id) async {
    if (id == 'back') {
      popOrHome(context);
      return;
    }
    if (id == 'error') {
      setState(() => _open = true);
      return;
    }
    if (id == 'add') {
      await _add();
      return;
    }
    final link = _find(id);
    if (link != null) await _delete(link);
  }

  Future<void> _add() async {
    final topic = _topic;
    if (_adding || _deleting != null || topic == null) return;
    setState(() {
      _adding = true;
      _failure = null;
      _open = false;
    });
    try {
      final added = await showUnitConnection(context, fixed: topic);
      if (added && mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  /// A tap on a link asks the backend to remove it. A refusal is shown in the
  /// error cell and the link stays.
  Future<void> _delete(UnitLink link) async {
    final topic = _topic;
    if (_deleting != null || _adding || topic == null) return;
    setState(() {
      _deleting = link.io.uuid;
      _failure = null;
      _open = false;
    });
    try {
      await UnitIoLinks(AppScope.of(context), topic).remove(link.io);
      if (!mounted) return;
      setState(() {
        _links = [
          for (final item in _links)
            if (item.io.uuid != link.io.uuid) item,
        ];
      });
      widget.onCountChanged?.call(_links.length);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _deleting = null);
    }
  }

  Future<void> _load() async {
    final request = ++_loadRequest;
    final model = AppScope.of(context);
    try {
      final topic = _topic ?? await model.readUnitIo(widget.uuid);
      if (!mounted || request != _loadRequest) return;
      final links = await UnitIoLinks(model, topic).load();
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _topic = topic;
        _links = links;
        _loading = false;
        _failure = null;
      });
      widget.onCountChanged?.call(links.length);
    } catch (error) {
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}
