import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../hex_page.dart';
import 'unit_form_parts.dart';
import 'units_chrome.dart';
import '../../locale/languages.dart';

/// Creates a unit. A repository may already be chosen via `repo`.
class UnitCreatePage extends StatefulWidget {
  const UnitCreatePage({this.repoUuid = '', this.repo, super.key});

  final String repoUuid;
  final RegistryRepo? repo;

  @override
  State<UnitCreatePage> createState() => _UnitCreatePageState();
}

class _UnitCreatePageState extends State<UnitCreatePage> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _form = UnitFormFields();
  RegistryRepo? _repo;
  String? _failure;
  String? _issue;
  var _open = false;
  var _loading = false;
  var _busy = false;

  bool get _ready => _repo != null && !_loading;

  @override
  void initState() {
    super.initState();
    final repo = widget.repo;
    if (repo != null && repo.uuid == widget.repoUuid) {
      _takeRepo(repo);
    } else if (widget.repoUuid.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadRepo(widget.repoUuid),
      );
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    const ids = ['repo', 'name', 'visibility', 'branch', 'updates', 'create'];
    final placed = cardBoard(ids, wide: wide);
    final image = model.cachedIcon(_repo?.iconUuid);
    final slots = <HexSlot>[
      for (final slot in placed) _slot(slot, language, image),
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

  HexSlot _slot(BoardSlot slot, String language, Uint8List? image) {
    final color = unitsColor;
    final ready = _ready;
    switch (slot.id) {
      case 'back':
        return backSlot(language, q: slot.q, r: slot.r);
      case 'repo':
        final caption = _repo == null
            ? null
            : repoCaption(_repo!.repositoryUrl);
        return HexSlot(
          id: 'repo',
          title: localized(
            language,
            'Выбрать репозиторий',
            'Select repository',
          ),
          footer: caption,
          color: color,
          busy: _loading,
          q: slot.q,
          r: slot.r,
          icon: image == null ? 'assets/icons/objects/repo.svg' : null,
          image: image,
        );
      case 'name':
        return unitFormNameSlot(
          slot,
          language,
          controller: _name,
          focusNode: _nameFocus,
          issue: _issue,
          enabled: ready,
        );
      case 'visibility':
        return unitFormVisibilitySlot(
          slot,
          language,
          fields: _form,
          enabled: ready,
          onPick: (id) => setState(() => _form.visibility = id),
        );
      case 'branch':
        return unitFormBranchSlot(
          slot,
          language,
          fields: _form,
          enabled: ready,
        );
      case 'updates':
        return unitFormUpdatesSlot(
          slot,
          language,
          fields: _form,
          enabled: ready,
        );
      case 'create':
        return HexSlot(
          id: 'create',
          title: localized(language, 'Создать', 'Create'),
          color: unitAddColor,
          busy: _busy,
          enabled: ready,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/actions/unit_add.svg',
        );
      default:
        return unitFormFallbackSlot(slot);
    }
  }

  Future<void> _tap(String id) async {
    switch (id) {
      case 'back':
        popOrHome(context);
      case 'error':
        setState(() => _open = true);
      case 'repo':
        if (_loading) return;
        final picked = await openPick<RegistryRepo>(context, '/units/new/repo');
        if (picked == null || !mounted) return;
        setState(() => _takeRepo(picked));
      case 'branch':
        final repo = _repo;
        if (!_ready || repo == null) return;
        final picked = await openPick<String>(
          context,
          '/units/new/branch?repo=${repo.uuid}',
          items: [for (final name in repo.branches) (id: name, label: name)],
        );
        if (picked == null || !mounted) return;
        setState(() => _form.takeBranch(picked));
      case 'updates':
        final repo = _repo;
        if (!_ready || repo == null || _form.branch.isEmpty) return;
        final picked = await _form.pickUpdates(context, repo.uuid);
        if (picked == null || !mounted) return;
        setState(() => _form.takeUpdates(picked));
      case 'create':
        await _create();
    }
  }

  Future<void> _loadRepo(String uuid) async {
    final model = AppScope.of(context);
    if (!model.signedIn || uuid.isEmpty) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failure = null;
      _open = false;
    });
    try {
      final repo = await model.readRepo(uuid);
      if (!mounted) return;
      setState(() => _takeRepo(repo));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  void _takeRepo(RegistryRepo repo) {
    if (_repo?.uuid != repo.uuid || !repo.branches.contains(_form.branch)) {
      _form.takeBranch('');
      if (repo.branches.length == 1) _form.takeBranch(repo.branches.single);
    }
    _repo = repo;
    _loading = false;
    _failure = null;
    _open = false;
  }

  Future<void> _create() async {
    if (_busy || !_ready) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    final repo = _repo;
    final name = _name.text.trim();
    if (repo == null) {
      setState(() {
        _failure = localized(
          language,
          'Выберите репозиторий',
          'Select a repository',
        );
      });
      return;
    }
    final problem = _form.problem(language, name);
    if (problem != null) {
      setState(() {
        _issue = problem.issue;
        _failure = problem.failure;
      });
      return;
    }
    setState(() {
      _busy = true;
      _issue = null;
      _failure = null;
      _open = false;
    });
    try {
      final unit = await model.createUnit({
        ..._form.body(name),
        'repo_uuid': repo.uuid,
      });
      if (!mounted) return;
      context.pushReplacement('/units/${unit.uuid}');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }
}

class UnitUpdatesPage extends StatefulWidget {
  const UnitUpdatesPage({
    required this.repoUuid,
    required this.branch,
    required this.auto,
    this.tag,
    this.tagUuid,
    this.asset,
    super.key,
  });

  final String repoUuid;
  final String branch;
  final bool auto;
  final String? tag;
  final String? tagUuid;
  final String? asset;

  @override
  State<UnitUpdatesPage> createState() => _UnitUpdatesPageState();
}

class _UnitUpdatesPageState extends State<UnitUpdatesPage> {
  late bool _auto = widget.auto;
  late String? _tag = widget.tag;
  late String? _tagUuid = widget.tagUuid;
  late String? _asset = widget.asset;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final placed = cardBoard([
      'auto',
      if (!_auto) 'versions',
      'asset',
    ], wide: wide);
    return HexPage(
      slots: [for (final slot in placed) _slot(slot, language)],
      onTap: _tap,
    );
  }

  HexSlot _slot(BoardSlot slot, String language) {
    if (slot.id == 'back') {
      return backSlot(language, q: slot.q, r: slot.r);
    }
    final (title, footer, icon) = switch (slot.id) {
      'auto' => (
        _auto
            ? localized(language, 'Автообновление', 'Auto-update')
            : unitHandsLabel(language, false),
        null,
        'status/flag.svg',
      ),
      'versions' => (
        localized(language, 'Версии', 'Versions'),
        _tag,
        'objects/commit.svg',
      ),
      _ => (
        localized(language, 'Файл релиза', 'Release asset'),
        _asset ??
            (!_auto && _tagUuid != null
                ? localized(language, 'Без файла', 'No asset')
                : null),
        'objects/file.svg',
      ),
    };
    return HexSlot(
      id: slot.id,
      title: title,
      footer: footer,
      color: unitsColor,
      enabled: slot.id != 'asset' || _auto || _tagUuid != null,
      q: slot.q,
      r: slot.r,
      icon: 'assets/icons/$icon',
    );
  }

  Future<void> _tap(String id) async {
    final query = {'repo': widget.repoUuid, 'branch': widget.branch};
    switch (id) {
      case 'back':
        givePick(
          context,
          UnitUpdateDraft(
            auto: _auto,
            tag: _tag,
            tagUuid: _tagUuid,
            asset: _asset,
          ),
        );
      case 'auto':
        setState(() {
          _auto = !_auto;
          _asset = null;
        });
      case 'versions':
        final route = Uri(path: '/units/new/versions', queryParameters: query);
        final picked = await openPick<RepoTag>(
          context,
          route.toString(),
          nested: true,
        );
        if (picked == null || !mounted || picked.uuid == _tagUuid) return;
        setState(() {
          _tag = picked.tag;
          _tagUuid = picked.uuid;
          _asset = null;
        });
      case 'asset':
        if (!_auto && _tagUuid == null) return;
        final route = Uri(
          path: '/units/new/asset',
          queryParameters: {...query, if (!_auto) 'tag_uuid': _tagUuid!},
        );
        final picked = await openPick<String>(
          context,
          route.toString(),
          nested: true,
        );
        if (picked == null || !mounted) return;
        setState(() => _asset = picked.isEmpty ? null : picked);
    }
  }
}
