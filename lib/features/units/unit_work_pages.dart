import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../navigation/back.dart';
import '../../units/unit.dart';
import '../hex_page.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

class UnitFilesPage extends StatefulWidget {
  const UnitFilesPage({required this.uuid, super.key});

  final String uuid;

  @override
  State<UnitFilesPage> createState() => _UnitFilesPageState();
}

class _UnitFilesPageState extends State<UnitFilesPage> {
  Unit? _unit;
  String? _failure;
  var _open = false;
  String? _pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final placed = cardBoard([
      'env',
      'topics',
      if (_unit?.selectedAssetAvailable == true) 'asset',
    ], wide: wide);
    final slots = <HexSlot>[for (final slot in placed) _slot(slot, language)];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: _tap);
  }

  HexSlot _slot(BoardSlot slot, String language) {
    if (slot.id == 'back') return backSlot(language, q: slot.q, r: slot.r);
    final (title, footer) = switch (slot.id) {
      'env' => (localized(language, 'Окружение', 'Environment'), '.env'),
      'topics' => (
        localized(language, 'Топики MQTT', 'MQTT topics'),
        'io_topics.yml',
      ),
      _ => (localized(language, 'Файл релиза', 'Release asset'), _unit?.asset),
    };
    return HexSlot(
      id: slot.id,
      title: title,
      footer: footer,
      color: unitsColor,
      enabled: _unit != null && _pending == null,
      busy: _pending == slot.id,
      q: slot.q,
      r: slot.r,
      icon: 'assets/icons/objects/file.svg',
    );
  }

  Future<void> _load() async {
    try {
      final unit = await AppScope.of(context).readUnit(widget.uuid);
      if (mounted) setState(() => _unit = unit);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    }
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
    final unit = _unit;
    if (unit == null || _pending != null) return;
    final model = AppScope.of(context);
    setState(() {
      _pending = id;
      _failure = null;
    });
    try {
      final tagUuid = unit.selectedTagUuid;
      final asset = unit.asset;
      final (filename, download) = switch (id) {
        'env' => ('.env', model.unitEnvFile(widget.uuid)),
        'topics' => ('io_topics.yml', model.unitIoTopics(widget.uuid)),
        'asset' when tagUuid != null && asset != null => (
          asset.split(RegExp(r'[/\\]')).last,
          model.unitFirmware(widget.uuid, tagUuid, asset),
        ),
        _ => throw StateError('Unknown Unit file'),
      };
      final bytes = await download;
      if (mounted) await model.saveBytes(filename, bytes);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }
}

/// Last step before a unit is removed. Back leaves it in place.
class UnitDeletePage extends StatefulWidget {
  const UnitDeletePage({required this.uuid, super.key});

  final String uuid;

  @override
  State<UnitDeletePage> createState() => _UnitDeletePageState();
}

class _UnitDeletePageState extends State<UnitDeletePage> {
  String? _failure;
  var _open = false;
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final placed = cardBoard(const ['confirm'], wide: wide);
    final slots = <HexSlot>[
      for (final slot in placed)
        slot.id == 'back'
            ? backSlot(language, q: slot.q, r: slot.r)
            : HexSlot(
                id: 'confirm',
                title: localized(language, 'Удалить аппарат', 'Delete unit'),
                color: errorColor,
                busy: _busy,
                q: slot.q,
                r: slot.r,
                icon: 'assets/icons/actions/trash.svg',
              ),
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

  Future<void> _tap(String id) async {
    if (id == 'back') {
      popOrHome(context);
      return;
    }
    if (id == 'error') {
      setState(() => _open = true);
      return;
    }
    if (id != 'confirm' || _busy) return;
    setState(() {
      _busy = true;
      _failure = null;
      _open = false;
    });
    try {
      await AppScope.of(context).deleteUnit(widget.uuid);
      if (!mounted) return;
      context.go('/units');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }
}
