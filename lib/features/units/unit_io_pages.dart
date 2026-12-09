import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/network_view.dart';
import '../../locale/failure.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../../units/unit_read.dart';
import '../../units/unit_signal.dart';
import '../../units/unit_view.dart';
import '../code/code_modal.dart';
import '../hex_page.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import 'unit_panels.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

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
        if (_ios.isNotEmpty)
          WorkspaceSurface(
            child: Column(
              children: [
                for (final (i, io) in _ios.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: workspaceBorder),
                  _row(io, language),
                ],
              ],
            ),
          ),
      ],
    );
    if (widget.embedded) return content;
    return WorkspacePage(
      title: title,
      onBack: () => popOrHome(context),
      child: content,
    );
  }

  Widget _row(UnitIo io, String language) {
    final metadata = [
      unitIoTypeLabel(language, io.type),
      unitVisibilityLabel(language, io.visibility),
    ].join(' · ');
    void open() {
      if (widget.pickOutput) {
        _chooseOutput(io.uuid);
      } else {
        context.push('/units/${widget.uuid}/io/${io.uuid}');
      }
    }

    return HintTarget(
      id: 'io',
      title: io.topic,
      color: unitIoTone(io.input),
      child: Semantics(
        label: io.topic,
        value: metadata,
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
          subtitle: Text(metadata),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: open,
        ),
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

class UnitIoPage extends StatefulWidget {
  const UnitIoPage({required this.unitUuid, required this.uuid, super.key});

  final String unitUuid;
  final String uuid;

  @override
  State<UnitIoPage> createState() => _UnitIoPageState();
}

class _UnitIoPageState extends State<UnitIoPage> {
  UnitIo? _io;
  int? _access;
  int? _links;
  String? _failure;
  var _loading = true;
  var _value = false;

  bool get _input =>
      _io?.input ?? AppScope.of(context).ioIsInput(widget.uuid) ?? true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final ring = unitIoTone(_input);
    final io = _io;
    final owned =
        io != null && unitOwnedBy(io.creatorUuid, model.target?.userUuid);
    final datapipe =
        owned && model.portraitOf(model.target?.url ?? '')?.datapipe != false;
    final signals =
        io?.input == true &&
        model.signalScope != null &&
        canSignalInput(io!, model.target?.userUuid);
    if (_value) {
      return UnitIoValuePanel(
        uuid: widget.uuid,
        input: _input,
        onClose: () => setState(() => _value = false),
      );
    }
    return WorkspacePage(
      title: io?.topic ?? localized(language, 'Топик', 'Topic'),
      subtitle: io == null
          ? null
          : '${unitIoTypeLabel(language, io.type)} · ${unitVisibilityLabel(language, io.visibility)}',
      onBack: () => popOrHome(context),
      actions: [
        if (owned)
          CatalogButton(
            label: localized(language, 'Настройки', 'Settings'),
            icon: Icons.settings_outlined,
            hint: 'settings',
            onPressed: () => _openPage('settings'),
          ),
        CatalogButton(
          label: localized(language, 'Обновить', 'Refresh'),
          icon: Icons.refresh,
          hint: 'card',
          onPressed: _loading ? null : _load,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure, retry: _load),
          if (io != null) ...[
            DetailSection(
              title: localized(language, 'Последнее значение', 'Latest value'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  SelectableText(
                    ioValueGlance(io.state),
                    style: const TextStyle(fontFamily: 'JetBrains Mono'),
                  ),
                  if (io.lastMessageError case final error?
                      when error.isNotEmpty)
                    SelectableText(
                      error,
                      style: const TextStyle(color: errorColor),
                    ),
                  CatalogButton(
                    label: localized(
                      language,
                      'Открыть значение',
                      'Open value',
                    ),
                    icon: Icons.code,
                    hint: 'value',
                    onPressed: () => setState(() => _value = true),
                  ),
                ],
              ),
            ),
            if (datapipe)
              DetailSection(
                title: 'DataPipe',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      io.pipeActive
                          ? localized(language, 'Включён', 'Enabled')
                          : localized(language, 'Выключен', 'Disabled'),
                      style: TextStyle(
                        color: io.pipeActive ? ring : workspaceSecondary,
                      ),
                    ),
                    if (io.pipeActive)
                      CatalogButton(
                        label: localized(
                          language,
                          'Редактировать YAML',
                          'Edit YAML',
                        ),
                        icon: Icons.edit_outlined,
                        hint: 'editor',
                        onPressed: () => _openPage('pipe/editor'),
                      ),
                    CatalogButton(
                      label: localized(
                        language,
                        'Управление DataPipe',
                        'Manage DataPipe',
                      ),
                      icon: Icons.hub_outlined,
                      hint: 'pipe',
                      onPressed: () => _openPage('pipe'),
                    ),
                  ],
                ),
              ),
            if (io.input || signals || owned && io.visibility == 'Private')
              DetailSection(
                title: localized(
                  language,
                  'Связи и доступ',
                  'Connections and access',
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (io.input)
                      Semantics(
                        value: _links?.toString(),
                        child: CatalogButton(
                          label: localized(language, 'Связи', 'Links'),
                          icon: Icons.link,
                          hint: 'links',
                          onPressed: () => _openPage('links'),
                        ),
                      ),
                    if (signals)
                      CatalogButton(
                        label: localized(language, 'Сигналы', 'Signals'),
                        icon: Icons.terminal,
                        hint: 'signals',
                        onPressed: () => _openPage('signals'),
                      ),
                    if (owned && io.visibility == 'Private')
                      Semantics(
                        value: _access?.toString(),
                        child: CatalogButton(
                          label: localized(language, 'Доступы', 'Access'),
                          icon: Icons.people_outline,
                          hint: 'access',
                          onPressed: () => _openPage('access'),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openPage(String section) async {
    await context.push('/units/${widget.unitUuid}/io/${widget.uuid}/$section');
    if (mounted) await _load();
  }

  Future<void> _load() async {
    if (_loading && _io != null) return;
    final model = AppScope.of(context);
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final io = await model.readUnitIo(widget.uuid);
      if (!mounted) return;
      setState(() {
        _io = io;
        _loading = false;
      });
      await _loadAccess(io);
      await _loadLinks(io);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  /// Outputs this input reads from. Only an input has the cell.
  Future<void> _loadLinks(UnitIo io) async {
    if (!io.input) {
      if (_links != null) setState(() => _links = null);
      return;
    }
    try {
      final links = await loadUnitLinks(AppScope.of(context), widget.uuid);
      if (mounted) setState(() => _links = links.length);
    } catch (_) {
      // The cell stays without a count; the links screen shows the error.
    }
  }

  /// Users and units together. Only the creator of a private node sees the cell.
  Future<void> _loadAccess(UnitIo io) async {
    final model = AppScope.of(context);
    if (io.visibility != 'Private' ||
        !unitOwnedBy(io.creatorUuid, model.target?.userUuid)) {
      if (_access != null) setState(() => _access = null);
      return;
    }
    try {
      final page = await model.accessGrants(
        resourceUuid: widget.uuid,
        resourceType: 'UnitIO',
        offset: 0,
        limit: 1,
      );
      if (mounted) setState(() => _access = page.count);
    } catch (_) {
      // The cell stays without a count; the access screen shows the error.
    }
  }
}

class UnitIoSettingsPage extends StatefulWidget {
  const UnitIoSettingsPage({required this.uuid, super.key});

  final String uuid;

  @override
  State<UnitIoSettingsPage> createState() => _UnitIoSettingsPageState();
}

class _UnitIoSettingsPageState extends State<UnitIoSettingsPage> {
  UnitIo? _io;
  String _visibility = 'Private';
  bool _rewritable = false;
  String? _failure;
  bool _loading = true;
  bool _busy = false;
  bool _saved = false;

  String _visibilityOf(UnitIo io) =>
      io.visibility.isEmpty ? 'Private' : io.visibility;

  bool _changed(UnitIo io) =>
      _visibility != _visibilityOf(io) ||
      (io.input && _rewritable != io.rewritable);

  @override
  void initState() {
    super.initState();
    _loadAfterLayout();
  }

  @override
  void didUpdateWidget(UnitIoSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uuid == oldWidget.uuid) return;
    _io = null;
    _failure = null;
    _loading = true;
    _busy = false;
    _saved = false;
    _loadAfterLayout();
  }

  void _loadAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final io = _io;
    final visibility = localized(language, 'Видимость', 'Visibility');
    final rewrite = localized(
      language,
      'Разрешить перезапись входа',
      'Allow overwriting the input',
    );
    return WorkspacePage(
      title: localized(language, 'Настройки узла', 'Node settings'),
      subtitle: io?.topic.isNotEmpty == true ? io!.topic : null,
      maxWidth: 720,
      onBack: () => popOrHome(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (_failure case final failure?)
            CatalogError(
              language: language,
              error: failure,
              retry: io == null ? _load : null,
            ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (io != null)
            DetailSection(
              title: localized(language, 'Параметры', 'Parameters'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Text(visibility),
                  HintTarget(
                    id: 'visibility',
                    title: visibility,
                    color: unitIoTone(io.input),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final level in unitVisibilities)
                          ChoiceChip(
                            selected: _visibility == level,
                            label: Text(unitVisibilityLabel(language, level)),
                            shape: const BeveledRectangleBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(5),
                              ),
                            ),
                            onSelected: !_busy
                                ? (_) => setState(() {
                                    _visibility = level;
                                    _saved = false;
                                  })
                                : null,
                          ),
                      ],
                    ),
                  ),
                  if (io.input) ...[
                    const Divider(height: 1, color: workspaceBorder),
                    HintTarget(
                      id: 'rewrite',
                      title: rewrite,
                      color: unitIoTone(true),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(rewrite),
                        value: _rewritable,
                        activeThumbColor: addColor,
                        activeTrackColor: addColor.withValues(alpha: 0.28),
                        onChanged: !_busy
                            ? (value) => setState(() {
                                _rewritable = value;
                                _saved = false;
                              })
                            : null,
                      ),
                    ),
                  ],
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      CatalogButton(
                        label: localized(language, 'Сохранить', 'Save'),
                        icon: Icons.check,
                        hint: 'save',
                        primary: true,
                        onPressed: !_busy && _changed(io) ? _save : null,
                      ),
                      if (_busy)
                        const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      if (_saved)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            localized(
                              language,
                              'Изменения сохранены',
                              'Changes saved',
                            ),
                            style: const TextStyle(color: addColor),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    final session = (model.target?.url, model.target?.userUuid);
    bool current() =>
        mounted &&
        widget.uuid == uuid &&
        session == (model.target?.url, model.target?.userUuid);

    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final io = await model.readUnitIo(uuid);
      if (current()) setState(() => _take(io));
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (current()) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final io = _io;
    if (_busy || io == null || !_changed(io)) return;
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    final session = (model.target?.url, model.target?.userUuid);
    bool current() =>
        mounted &&
        widget.uuid == uuid &&
        session == (model.target?.url, model.target?.userUuid);

    setState(() {
      _busy = true;
      _saved = false;
      _failure = null;
    });
    try {
      final saved = await model.updateUnitIo(uuid, {
        'visibility_level': _visibility,
        if (io.input && _rewritable != io.rewritable)
          'is_rewritable_input': _rewritable,
      });
      if (current()) {
        setState(() {
          _take(saved);
          _saved = true;
        });
      }
    } catch (error) {
      if (current()) setState(() => _failure = '$error');
    } finally {
      if (current()) setState(() => _busy = false);
    }
  }

  void _take(UnitIo io) {
    _io = io;
    _visibility = _visibilityOf(io);
    _rewritable = io.rewritable;
  }
}

/// One link of an input: the unit it reads from and the output it reads.
typedef UnitLink = ({Unit unit, UnitIo io});

/// Every output linked to [inputUuid], with the unit that owns it.
Future<List<UnitLink>> loadUnitLinks(AppModel model, String inputUuid) async {
  final links = <UnitLink>[];
  var offset = 0;
  final limit = model.pageLimit;
  while (true) {
    final page = await model.listUnits(
      offset: offset,
      limit: limit,
      query: UnitQuery()..owner = 'all',
      inputUuid: inputUuid,
      includeIos: true,
    );
    for (final unit in page.units) {
      for (final io in unit.ios) {
        links.add((unit: unit, io: io));
      }
    }
    offset += page.units.length;
    if (page.units.isEmpty || offset >= page.count) break;
  }
  return links;
}

class UnitLinksPage extends StatefulWidget {
  const UnitLinksPage({required this.unitUuid, required this.uuid, super.key});

  final String unitUuid;
  final String uuid;

  @override
  State<UnitLinksPage> createState() => _UnitLinksPageState();
}

class _UnitLinksPageState extends State<UnitLinksPage> {
  List<UnitLink> _links = const [];
  String? _failure;
  var _open = false;
  var _loading = true;
  var _adding = false;

  /// Output uuid of the link being deleted.
  String? _deleting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final ids = ['add', for (final link in _links) 'link:${link.io.uuid}'];
    final placed = cardBoard(ids, wide: wide);
    final mixed = Color.lerp(unitsColor, unitOutputColor, 0.5)!;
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

  /// The unit name above, the output topic below, the borders of both colors.
  HexSlot _linkSlot(BoardSlot slot, Color mixed) {
    final link = _find(slot.id);
    return HexSlot(
      id: slot.id,
      title: link?.unit.name ?? '',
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
    if (_adding) return;
    final output = await openPick<String>(context, '/units/pick?outputs=1');
    if (output == null || !mounted) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final url = model.target?.url;
    final token = model.target?.token;
    setState(() {
      _adding = true;
      _failure = null;
      _open = false;
    });
    try {
      final result = await model.checkLinkCompatibility(
        outputUuid: output,
        inputUuid: widget.uuid,
      );
      if (!mounted) return;
      final path = result.path.isEmpty ? r'$' : result.path.join('.');
      if (!result.compatible) {
        final reason = _compatibilityIssue(result.issue);
        throw LocalFailure(
          'Выход и вход несовместимы. $path — ${reason.$1}.',
          'Output and input are incompatible. $path — ${reason.$2}.',
        );
      }
      if (result.dependsOnValue) {
        setState(() => _adding = false);
        final confirmed = await showCodeText(
          context,
          title: localized(
            language,
            'Условная совместимость',
            'Conditional compatibility',
          ),
          color: unitLinkColor,
          text: localized(
            language,
            'Вход примет только подходящие значения поля $path.',
            'The input accepts only matching values at $path.',
          ),
          confirmLabel: localized(language, 'Связать', 'Link'),
        );
        if (!confirmed || !mounted) return;
        setState(() => _adding = true);
      }
      if (model.target?.url != url || model.target?.token != token) return;
      await model.createIoLink(outputUuid: output, inputUuid: widget.uuid);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  (String, String) _compatibilityIssue(String? issue) => switch (issue) {
    'type' => ('разные типы', 'different types'),
    'nullable' => ('вход не принимает null', 'the input rejects null'),
    'unit' => ('разные единицы измерения', 'different units of measurement'),
    'range' => ('разные диапазоны', 'different ranges'),
    'length' => ('разные ограничения длины', 'different length limits'),
    'required_field' => (
      'нет обязательного поля',
      'a required field is missing',
    ),
    'extra_field' => ('лишнее поле', 'an extra field is present'),
    'variant' => ('несовместимые варианты', 'incompatible variants'),
    'enum' => ('разные наборы значений', 'different allowed values'),
    _ => ('проверьте контракт поля', 'check the field contract'),
  };

  /// A tap on a link asks the backend to remove it. A refusal is shown in the
  /// error cell and the link stays.
  Future<void> _delete(UnitLink link) async {
    if (_deleting != null || _adding) return;
    setState(() {
      _deleting = link.io.uuid;
      _failure = null;
      _open = false;
    });
    try {
      await AppScope.of(context)
          .deleteIoLink(outputUuid: link.io.uuid, inputUuid: widget.uuid);
      if (!mounted) return;
      setState(() => _deleting = null);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _deleting = null;
        _failure = '$error';
      });
    }
  }

  Future<void> _load() async {
    try {
      final links = await loadUnitLinks(AppScope.of(context), widget.uuid);
      if (!mounted) return;
      setState(() {
        _links = links;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}

class UnitPipeDataPage extends StatefulWidget {
  const UnitPipeDataPage({
    required this.uuid,
    required this.scope,
    this.initialType,
    super.key,
  });

  final String uuid;
  final int scope;
  final String? initialType;

  @override
  State<UnitPipeDataPage> createState() => _UnitPipeDataPageState();
}

class _UnitPipeDataPageState extends State<UnitPipeDataPage> {
  late String _type = pipePolicies.contains(widget.initialType)
      ? widget.initialType!
      : 'LastValue';
  var _offset = 0;
  var _count = 0;
  List<PipeRow> _rows = const [];
  String? _failure;
  var _open = false;
  var _loading = true;
  var _ticket = 0;

  Color get _tone => unitPipeColor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(UnitPipeDataPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scope == oldWidget.scope) return;
    _offset = 0;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final limit = AppScope.of(context).cappedLimit(headPageLimit(widget.scope));
    final board = listBoard(
      tick: widget.scope,
      head: const ['filter', 'window'],
      ids: [for (var i = 0; i < _rows.length; i++) '$i'],
      prefix: 'row:',
      total: _count,
      wide: wide,
    );
    final slots = <HexSlot>[
      for (final slot in board.slots)
        switch (slot.id) {
          'back' => backSlot(language, q: slot.q, r: slot.r),
          'filter' => HexSlot(
            id: 'filter',
            title: localized(language, 'Политика', 'Policy'),
            color: _tone,
            q: slot.q,
            r: slot.r,
            tappable: false,
            body: ChoiceWords(
              choices: [
                for (final type in pipePolicies) (id: type, label: type),
              ],
              selected: (id) => _type == id,
              onTap: (id) {
                setState(() {
                  _type = id;
                  _offset = 0;
                });
                _load();
              },
            ),
          ),
          'window' => HexSlot(
            id: 'window',
            title: localized(language, 'Страница', 'Page'),
            color: _tone,
            busy: _loading,
            q: slot.q,
            r: slot.r,
            body: UnitWindow(
              language: language,
              offset: _offset,
              limit: limit,
              count: _count,
              capacity: AppScope.of(context)
                  .pageCapacity(headPageLimit(scaleTickMax)),
              onStep: (direction) {
                final next = pageShift(
                  direction: direction,
                  offset: _offset,
                  limit: limit,
                  count: _count,
                  capacity: AppScope.of(context)
                      .pageCapacity(headPageLimit(scaleTickMax)),
                );
                if (next == null) return;
                setState(() => _offset = next);
                _load();
              },
            ),
          ),
          _ => HexSlot(
            id: slot.id,
            title: _rowTitle(slot.id),
            footer: _rowTime(slot.id),
            color: _tone,
            q: slot.q,
            r: slot.r,
            tappable: false,
          ),
        },
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(
      slots: slots,
      onTap: (id) {
        if (id == 'back') popOrHome(context);
        if (id == 'error') setState(() => _open = true);
      },
      list: true,
    );
  }

  String _rowTitle(String id) {
    final index = int.tryParse(id.startsWith('row:') ? id.substring(4) : '');
    if (index == null || index < 0 || index >= _rows.length) return '';
    return _rows[index].text;
  }

  String? _rowTime(String id) {
    final index = int.tryParse(id.startsWith('row:') ? id.substring(4) : '');
    if (index == null || index < 0 || index >= _rows.length) return null;
    return shortStamp(_rows[index].time);
  }

  Future<void> _load() async {
    if (!mounted) return;
    final ticket = ++_ticket;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final page = await AppScope.of(context).pipeData(
        uuid: widget.uuid,
        type: _type,
        offset: _offset,
        limit: AppScope.of(context).cappedLimit(headPageLimit(widget.scope)),
      );
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _rows = page.rows;
        _count = page.count;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }
}
