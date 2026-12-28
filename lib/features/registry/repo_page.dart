import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../account/alerts.dart';
import '../../app_scope.dart';
import '../../hive/hex_order.dart';
import '../../hive/hint.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../registry/repo.dart';
import '../units/repository_tags_page.dart';
import '../workspace/avatar_editor.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/detail_tabs.dart';
import '../workspace/workspace_page.dart';
import 'credentials_page.dart';

class RepoPage extends StatefulWidget {
  const RepoPage({
    required this.uuid,
    this.initialBranch,
    this.showCredentials = false,
    super.key,
  });

  final String uuid;
  final String? initialBranch;
  final bool showCredentials;

  @override
  State<RepoPage> createState() => _RepoPageState();
}

class _RepoPageState extends State<RepoPage> {
  final _contentScroll = ScrollController(keepScrollOffset: false);
  RegistryRepo? _repo;
  String? _failure;
  late var _credentials = widget.showCredentials;
  var _confirmDelete = false;
  String? _pending;
  var _loading = true;
  var _versionsRevision = 0;
  Timer? _clock;
  Timer? _poll;
  DateTime? _syncUntil;
  var _sawUpdating = false;
  var _polling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(RepoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uuid == widget.uuid) return;
    _stopWatch();
    _repo = null;
    _pending = null;
    _credentials = widget.showCredentials;
    _confirmDelete = false;
    _load();
  }

  @override
  void dispose() {
    _stopWatch();
    _contentScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final repo = _repo;
    final private = repo?.public == false;
    final owned = repoOwnedBy(repo, model.target?.userUuid);
    final title = repo == null
        ? localized(language, 'Репозиторий', 'Repository')
        : repoCaption(repo.repositoryUrl, maxLength: null);
    final label = localized(
      language,
      'Синхронизировать репо',
      'Synchronize repo',
    );
    final credentials = _credentials && private;
    final versionsTitle = localized(
      language,
      'Ветки и версии',
      'Branches and versions',
    );
    final credentialsTitle = localized(
      language,
      'Учётные данные',
      'Credentials',
    );
    final status = _syncFooter(language, repo);
    final syncError = repo?.syncError?.trim() ?? '';
    final syncFailed = repo?.syncStatus == 'Error' || syncError.isNotEmpty;
    final portrait = repo == null ? null : _portrait(repo, language);
    void showCredentials(bool value) {
      if (_credentials == value) return;
      if (_contentScroll.hasClients) _contentScroll.jumpTo(0);
      setState(() => _credentials = value);
    }

    final navigation = DetailTabs(
      label: localized(language, 'Раздел репозитория', 'Repository section'),
      value: credentials,
      tabs: [
        DetailTab(
          value: false,
          label: versionsTitle,
          icon: Icons.sell_outlined,
          hint: 'versions',
        ),
        DetailTab(
          value: true,
          label: credentialsTitle,
          icon: Icons.key_outlined,
          hint: 'credentials',
        ),
      ],
      onChanged: showCredentials,
    );
    return WorkspacePage(
      title: title,
      onBack: () => popOrHome(context),
      actions: [
        if (repo != null) ...[
          Semantics(
            value: status,
            child: CatalogButton(
              label: label,
              icon: Icons.sync,
              hint: 'sync',
              onPressed: _pending != null || _syncUntil != null ? null : _sync,
            ),
          ),
        ],
        CatalogButton(
          label: localized(language, 'Обновить', 'Refresh'),
          icon: Icons.refresh,
          hint: 'card',
          onPressed: _loading || _pending != null ? null : _refresh,
        ),
      ],
      primaryAction: repo != null
          ? CatalogButton(
              label: localized(language, 'Создать аппарат', 'Create unit'),
              icon: Icons.add,
              hint: 'unit',
              primary: true,
              onPressed:
                  !model.signedIn ||
                      repo.creationBlocked ||
                      _pending == 'block-creation'
                  ? null
                  : () => context.push(
                      '/units/new?repo=${widget.uuid}',
                      extra: repo,
                    ),
            )
          : null,
      scrollable: false,
      child: DetailViewport(
        controller: _contentScroll,
        side: repo == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [?portrait, if (private) navigation.sidebar()],
              ),
        compactNavigation: private ? navigation.selector() : null,
        content: (context, _, compact) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (_loading || _pending != null)
              const LinearProgressIndicator(minHeight: 2),
            if (_failure case final failure?)
              CatalogError(language: language, error: failure),
            if (repo != null) ...[
              _syncTile(
                language,
                status,
                syncError,
                lastSync: repo.syncLast,
                tone: syncFailed
                    ? WorkspaceStatusTone.error
                    : _syncUntil != null || repo.syncStatus == 'Updating'
                    ? WorkspaceStatusTone.pending
                    : repo.syncStatus == 'Updated'
                    ? WorkspaceStatusTone.success
                    : WorkspaceStatusTone.neutral,
              ),
              if (compact) ?portrait,
              if (model.federationApiAvailable &&
                  model.target?.managesPeers == true)
                HintTarget(
                  id: 'block-creation',
                  title: localized(
                    language,
                    'Запретить создание аппаратов',
                    'Block unit creation',
                  ),
                  color: workspaceSecondary,
                  child: WorkspaceSurface(
                    child: SwitchListTile(
                      key: const ValueKey('block-creation'),
                      title: Text(
                        localized(
                          language,
                          'Запретить создание аппаратов',
                          'Block unit creation',
                        ),
                      ),
                      subtitle: Text(
                        localized(
                          language,
                          'Для этого репозитория на текущем инстансе.',
                          'For this repository on the current instance.',
                        ),
                      ),
                      value: repo.creationBlocked,
                      onChanged:
                          _loading || _pending != null || _syncUntil != null
                          ? null
                          : _blockCreation,
                    ),
                  ),
                )
              else if (repo.creationBlocked)
                Text(
                  localized(
                    language,
                    'Создание аппаратов запрещено на этом инстансе.',
                    'Unit creation is blocked on this instance.',
                  ),
                ),
              if (credentials)
                DetailSection(
                  title: credentialsTitle,
                  child: CredentialsPage(uuid: widget.uuid, embedded: true),
                )
              else ...[
                _manifestDetails(repo, language),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    _heading(context, versionsTitle),
                    RepositoryTagsPage(
                      key: ValueKey(widget.uuid),
                      repoUuid: widget.uuid,
                      repository: repo,
                      branch: widget.initialBranch,
                      branches: repo.branches,
                      pick: false,
                      scope: scaleTickMax,
                      path: '/registry/repo/${widget.uuid}/versions',
                      embedded: true,
                      refreshRevision: _versionsRevision,
                    ),
                  ],
                ),
              ],
              if (owned && repo.childUnitCount == 0) _deletion(language),
            ],
          ],
        ),
      ),
    );
  }

  Widget _portrait(RegistryRepo repo, String language) {
    final model = AppScope.of(context);
    final git = repo.gitPage;
    return DetailPortrait(
      footer: git == null
          ? null
          : CatalogButton(
              key: const ValueKey('repo-git-link'),
              label: localized(language, 'Открыть в Git', 'Open in Git'),
              icon: Icons.open_in_new,
              hint: 'repository-link',
              fullWidth: true,
              onPressed: () => model.openExternal(git),
            ),
      portrait: AvatarEditor(
        image: model.cachedIcon(repo.iconUuid),
        icon: 'assets/icons/objects/repo.svg',
        language: language,
        hint: 'card',
        editable: false,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 5,
        children: [
          WorkspaceStatusText(
            label: repoAccessLabel(language, repo.public),
            tone: WorkspaceStatusTone.fromVisibility(
              repo.public ? 'Public' : 'Private',
            ),
            compact: true,
          ),
          Text(
            localized(
              language,
              'Аппараты · ${repo.childUnitCount}',
              'Units · ${repo.childUnitCount}',
            ),
            style: const TextStyle(color: workspaceSecondary),
          ),
          if (repo.latestRelease case final latest?)
            Text(
              localized(
                language,
                'Последний релиз · ${latest.tag}',
                'Latest release · ${latest.tag}',
              ),
              style: const TextStyle(color: workspaceSecondary),
            ),
        ],
      ),
    );
  }

  Widget _heading(BuildContext context, String label) => Semantics(
    header: true,
    child: Text(label, style: Theme.of(context).textTheme.titleLarge),
  );

  Widget _manifestDetails(RegistryRepo repo, String language) {
    final manifest = repo.manifest;
    return DetailSection(
      title: localized(language, 'Прошивка', 'Firmware'),
      child: manifest == null
          ? Text(
              repo.hasManifest
                  ? localized(
                      language,
                      'Нет сведений для поиска',
                      'Search information unavailable',
                    )
                  : localized(
                      language,
                      'Манифест не найден',
                      'Manifest not found',
                    ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    _manifestFact(
                      localized(language, 'Название', 'Name'),
                      manifest.name,
                    ),
                    _manifestFact(
                      localized(language, 'Тип', 'Type'),
                      manifest.type,
                    ),
                  ],
                ),
                if (manifest.description.trim().isNotEmpty)
                  SelectableText(manifest.description),
                if (manifest.platforms.isNotEmpty) ...[
                  Text(
                    localized(language, 'Платформы', 'Platforms'),
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final platform in manifest.platforms)
                        WorkspaceStatusText(label: platform, compact: true),
                    ],
                  ),
                ],
              ],
            ),
    );
  }

  Widget _manifestFact(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      Text(label, style: const TextStyle(color: workspaceSecondary)),
      SelectableText(
        value.isEmpty ? '—' : value,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ],
  );

  Widget _syncTile(
    String language,
    String? status,
    String error, {
    required String? lastSync,
    required WorkspaceStatusTone tone,
  }) => WorkspaceSurface(
    key: const ValueKey('repo-sync-tile'),
    isError: tone == WorkspaceStatusTone.error,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _heading(
              context,
              localized(language, 'Синхронизация', 'Synchronization'),
            ),
            WorkspaceStatusText(
              key: const ValueKey('repo-sync-status'),
              label: status == null || status.isEmpty ? '—' : status,
              tone: tone,
              live: true,
            ),
            if (shortStamp(lastSync) != '—')
              Text(
                shortStamp(lastSync),
                style: const TextStyle(color: workspaceSecondary),
              ),
          ],
        ),
        if (error.isNotEmpty) ...[
          SelectableText(describeFailure(error, language)),
          CatalogButton(
            label: localized(language, 'Скопировать', 'Copy'),
            icon: Icons.copy,
            hint: 'button-copy',
            onPressed: () => Clipboard.setData(ClipboardData(text: error)),
          ),
        ],
      ],
    ),
  );

  Widget _deletion(String language) => WorkspaceSurface(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (_confirmDelete)
          Text(
            localized(
              language,
              'Удалить репозиторий из Pepeunit?',
              'Delete this repository from Pepeunit?',
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_confirmDelete)
              CatalogButton(
                label: localized(language, 'Отмена', 'Cancel'),
                hint: 'cancel',
                onPressed: _pending == null
                    ? () => setState(() => _confirmDelete = false)
                    : null,
              ),
            CatalogButton(
              label: _confirmDelete
                  ? localized(
                      language,
                      'Подтвердить удаление',
                      'Confirm deletion',
                    )
                  : localized(language, 'Удалить', 'Delete'),
              icon: Icons.delete_outline,
              hint: 'delete',
              primary: true,
              danger: true,
              onPressed: _pending != null
                  ? null
                  : _confirmDelete
                  ? _delete
                  : () => setState(() => _confirmDelete = true),
            ),
          ],
        ),
      ],
    ),
  );

  Future<void> _load() async {
    final model = AppScope.of(context);
    final uuid = widget.uuid;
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
      final repo = await model.readRepo(uuid);
      if (!mounted || widget.uuid != uuid) return;
      setState(() {
        _repo = repo;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || widget.uuid != uuid) return;
      setState(() {
        _loading = false;
        _failure = '$error';
      });
    }
  }

  Future<void> _refresh() async {
    if (_pending != null || _loading) return;
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    setState(() {
      _pending = 'card';
      _failure = null;
    });
    try {
      final repo = await model.readRepo(uuid);
      if (!mounted || widget.uuid != uuid) return;
      setState(() {
        _repo = repo;
        _versionsRevision++;
        _pending = null;
      });
    } catch (error) {
      if (!mounted || widget.uuid != uuid) return;
      setState(() {
        _pending = null;
        _failure = '$error';
      });
    }
  }

  Future<void> _delete() async {
    if (_pending != null) return;
    final model = AppScope.of(context);
    setState(() {
      _pending = 'delete';
      _failure = null;
    });
    try {
      await model.deleteRepo(widget.uuid);
      if (!mounted) return;
      setState(() => _pending = null);
      popOrHome(context);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pending = null;
        _failure = '$error';
      });
    }
  }

  String? _syncFooter(String language, RegistryRepo? repo) {
    final until = _syncUntil;
    if (until != null) return cooldownClock(until.difference(DateTime.now()));
    if (repo == null) return null;
    return repoSyncLabel(language, repo.syncStatus);
  }

  void _stopWatch() {
    _clock?.cancel();
    _poll?.cancel();
    _clock = null;
    _poll = null;
    _syncUntil = null;
    _sawUpdating = false;
    _polling = false;
  }

  void _finishWatch() {
    if (_syncUntil == null && _clock == null && _poll == null) return;
    _stopWatch();
    if (mounted) setState(() {});
  }

  void _tickWatch() {
    final until = _syncUntil;
    if (!mounted || until == null) return;
    if (!DateTime.now().isBefore(until)) {
      _finishWatch();
      return;
    }
    setState(() {});
  }

  Future<void> _pollRepo() async {
    final until = _syncUntil;
    if (_polling || until == null || !mounted) return;
    if (!DateTime.now().isBefore(until)) {
      _finishWatch();
      return;
    }
    _polling = true;
    final model = AppScope.of(context);
    try {
      final repo = await model.readRepo(widget.uuid);
      if (!mounted || _syncUntil != until) return;
      final updating = repo.syncStatus == 'Processing';
      final synced =
          repo.syncStatus == 'Updated' &&
          (_sawUpdating || repo.syncLast != _repo?.syncLast);
      final done = (_sawUpdating && !updating) || synced;
      if (updating) _sawUpdating = true;
      setState(() {
        _repo = repo;
        if (synced) _versionsRevision++;
      });
      if (done || !DateTime.now().isBefore(until)) _finishWatch();
    } catch (_) {
      // One missed read should not end the minute.
    } finally {
      if (_syncUntil == until) _polling = false;
    }
  }

  Future<void> _blockCreation(bool blocked) async {
    if (_pending != null || _loading) return;
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    setState(() {
      _pending = 'block-creation';
      _failure = null;
    });
    try {
      await model.blockUnitCreation(uuid, blocked);
      if (mounted && widget.uuid == uuid) await _load();
    } catch (error) {
      if (mounted && widget.uuid == uuid) setState(() => _failure = '$error');
    } finally {
      if (mounted && widget.uuid == uuid) setState(() => _pending = null);
    }
  }

  Future<void> _sync() async {
    if (_pending != null || _syncUntil != null) return;
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    setState(() {
      _pending = 'sync';
      _failure = null;
    });
    try {
      await model.updateLocalRepo(uuid);
      if (!mounted || widget.uuid != uuid) return;
      _stopWatch();
      _syncUntil = DateTime.now().add(const Duration(minutes: 1));
      setState(() {
        _pending = null;
      });
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tickWatch());
      _poll = Timer.periodic(const Duration(seconds: 10), (_) {
        unawaited(_pollRepo());
      });
      await _pollRepo();
    } catch (error) {
      if (!mounted || widget.uuid != uuid) return;
      setState(() {
        _pending = null;
        _failure = '$error';
      });
    }
  }
}
