import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../navigation/back.dart';
import '../../navigation/pick.dart';
import '../../registry/repo.dart';
import '../../units/unit.dart';
import '../hex_page.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'unit_editor_fields.dart';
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
  final _scroll = ScrollController();
  final _name = TextEditingController();
  final _form = UnitFormFields(auto: true);
  RegistryRepo? _repo;
  String? _failure;
  bool _edited = false;
  var _loading = false;
  var _busy = false;

  bool get _ready => _repo?.creationBlocked == false && !_loading;

  @override
  void initState() {
    super.initState();
    final repo = widget.repo;
    if (repo != null && repo.uuid == widget.repoUuid) {
      _takeRepo(repo);
    } else if (widget.repoUuid.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadRepo(widget.repoUuid);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    String t(String ru, String en) => localized(language, ru, en);
    final repo = _repo;
    final problem = _form.problem(language, _name.text);
    final nameError = _edited ? problem?.issue : null;
    final canCreate = _ready && !_busy && problem == null;
    CatalogButton create({bool compact = false}) => CatalogButton(
      label: t('Создать', 'Create'),
      icon: Icons.add,
      iconOnly: compact,
      hint: 'create',
      primary: true,
      busy: _busy,
      onPressed: canCreate ? _create : null,
    );
    final theme = Theme.of(context).textTheme;
    Widget field(
      String label,
      Widget control,
      String help, {
      bool error = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(label, style: theme.titleSmall),
        control,
        Text(
          help,
          style: theme.bodySmall?.copyWith(
            color: error ? WorkspaceStatusTone.error.color : workspaceSecondary,
          ),
        ),
      ],
    );
    final repository = field(
      t('Репозиторий', 'Repository'),
      CatalogButton(
        label: repo == null
            ? t('Выбрать репозиторий', 'Select repository')
            : repo.gitPage?.pathSegments.last ??
                  repoCaption(repo.repositoryUrl),
        icon: repo == null ? Icons.code : Icons.swap_horiz,
        hint: 'repo',
        fullWidth: true,
        onPressed: _loading || _busy ? null : _selectRepo,
      ),
      repo == null
          ? t(
              'Выберите репозиторий для настройки прошивки.',
              'Select a repository to configure the firmware.',
            )
          : repoCaption(repo.repositoryUrl, maxLength: null),
    );
    final name = field(
      t('Имя', 'Name'),
      UnitNameField(
        name: _name,
        enabled: !_busy,
        language: language,
        hint: t('Например, Stream', 'For example, Stream'),
        onChanged: (_) => setState(() {
          _edited = true;
          if (_ready) _failure = null;
        }),
        onSave: canCreate ? _create : null,
      ),
      nameError ?? UnitFormFields.nameHint(language),
      error: nameError != null,
    );
    return WorkspacePage(
      title: t('Новый аппарат', 'New unit'),
      maxWidth: 880,
      onBack: () => popOrHome(context),
      primaryAction: create(),
      compactActions: [create(compact: true)],
      scrollable: false,
      contentController: _scroll,
      child: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            if (_failure case final failure?)
              CatalogError(language: language, error: failure),
            WorkspaceSurface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  LayoutBuilder(
                    builder: (context, bounds) {
                      if (bounds.maxWidth < 560) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 14,
                          children: [repository, name],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [
                          Expanded(child: repository),
                          Expanded(child: name),
                        ],
                      );
                    },
                  ),
                  if (!model.federationApiAvailable)
                    UnitVisibilityField(
                      visibility: _form.visibility,
                      language: language,
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _form.visibility = value),
                    ),
                  if (repo?.creationBlocked == true)
                    WorkspaceStatusText(
                      tone: WorkspaceStatusTone.warning,
                      label: t(
                        'Создание аппаратов из этого репозитория запрещено. Выберите другой репозиторий.',
                        'Unit creation is blocked for this repository. Select another one.',
                      ),
                    ),
                ],
              ),
            ),
            if (repo != null && !repo.creationBlocked)
              UnitReleaseFields(
                repoUuid: repo.uuid,
                branches: repo.branches,
                fields: _form,
                language: language,
                enabled: !_busy,
                onChange: () => setState(() => _failure = null),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectRepo() async {
    final picked = await openPick<RegistryRepo>(context, '/units/new/repo');
    if (picked == null || !mounted) return;
    setState(() => _takeRepo(picked));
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
  }

  Future<void> _create() async {
    final model = AppScope.of(context);
    final repo = _repo;
    final name = _name.text.trim();
    if (_busy ||
        repo == null ||
        !_ready ||
        _form.problem(model.vault.language, name) != null) {
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final unit = await model.createUnit({
        ..._form.body(name, visibilityEnabled: !model.federationApiAvailable),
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
