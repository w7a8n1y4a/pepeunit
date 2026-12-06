import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/alerts.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_motion.dart';
import '../../hive/hex_scene.dart';
import '../../instances/network_view.dart';
import '../../navigation/back.dart';
import '../../registry/registry_view.dart';
import '../../registry/repo.dart';
import '../hex_page.dart';
import '../network/line_cell.dart';
import 'registry_chrome.dart';
import '../../locale/languages.dart';

class RepoPage extends StatefulWidget {
  const RepoPage({required this.uuid, super.key});

  final String uuid;

  @override
  State<RepoPage> createState() => _RepoPageState();
}

class _RepoPageState extends State<RepoPage> {
  RegistryRepo? _repo;
  String? _failure;
  var _open = false;
  String? _pending;
  HexEcho? _echo;
  var _loading = true;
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
    _load();
  }

  @override
  void dispose() {
    _stopWatch();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final color = registryColor;
    final wide = hexWide(MediaQuery.sizeOf(context));
    final repo = _repo;
    final placed = cardBoard(
      repoMenuIds(
        private: repo != null && !repo.public,
        owned: repoOwnedBy(repo, model.target?.userUuid),
      ),
      wide: wide,
    );
    final slots = <HexSlot>[
      for (final slot in placed) _slot(slot, language, color, model),
    ];
    appendError(
      slots,
      message: _failure,
      open: _open,
      language: language,
      wide: wide,
    );
    return HexPage(slots: slots, onTap: _tap, echo: _echo);
  }

  HexSlot _slot(BoardSlot slot, String language, Color color, AppModel model) {
    final repo = _repo;
    switch (slot.id) {
      case 'back':
        return backSlot(language, q: slot.q, r: slot.r);
      case 'card':
        if (repo == null) {
          return HexSlot(
            id: 'card',
            title: localized(language, 'Репозиторий', 'Repository'),
            color: color,
            busy: _loading || _pending == 'card',
            q: slot.q,
            r: slot.r,
            icon: 'assets/icons/objects/repo.svg',
          );
        }
        return repoMark(
          id: 'card',
          repo: repo,
          language: language,
          q: slot.q,
          r: slot.r,
          image: model.cachedIcon(repo.iconUuid),
          busy: _loading || _pending == 'card',
        );
      case 'summary':
        final pages = repo == null
            ? const <SummaryPage>[]
            : [
                for (final page in repoSummaries(repo, language))
                  SummaryPage(
                    title: page.title,
                    lines: page.lines,
                    firstLineUrl: page.firstLineUrl,
                  ),
              ];
        return HexSlot(
          id: 'summary',
          title: localized(language, 'Сводка', 'Summary'),
          color: color,
          q: slot.q,
          r: slot.r,
          tappable: false,
          body: MetricsCell(
            lines: pages.isEmpty ? const ['—'] : pages.first.lines,
            pages: pages,
            linkColor: color,
            prevLabel: localized(
              language,
              'Предыдущая сводка',
              'Previous summary',
            ),
            nextLabel: localized(language, 'Следующая сводка', 'Next summary'),
          ),
        );
      case 'unit':
        return HexSlot(
          id: 'unit',
          title: localized(language, 'Создать аппарат', 'Create unit'),
          color: addColor,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/actions/unit_add.svg',
          enabled: model.target?.signedIn == true,
        );
      case 'sync':
        final watching = _syncUntil != null;
        return HexSlot(
          id: 'sync',
          title: localized(
            language,
            'Синхронизировать репо',
            'Synchronize repo',
          ),
          footer: _syncFooter(language, repo),
          color: watching
              ? hexMuted
              : (repo?.syncStatus == 'Error' ? errorColor : color),
          enabled: !watching,
          busy: _pending == 'sync',
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/actions/reload.svg',
        );
      case 'credentials':
        return HexSlot(
          id: 'credentials',
          title: localized(language, 'Креды', 'Credentials'),
          color: color,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/objects/key.svg',
        );
      case 'branches':
        final count = repo?.branches.length;
        return HexSlot(
          id: 'branches',
          title: localized(language, 'Ветки', 'Branches'),
          footer: count == null ? null : pieceCount(language, count),
          color: color,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/objects/repo.svg',
        );
      case 'versions':
        final release = repo?.latestRelease;
        return HexSlot(
          id: 'versions',
          title: localized(language, 'Версии', 'Versions'),
          footer: release == null ? null : tailText(release.tag, 12),
          footerLeft: release?.assetCount.toString(),
          color: color,
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/objects/commit.svg',
        );
      case 'delete':
        return HexSlot(
          id: 'delete',
          title: localized(language, 'Удалить', 'Delete'),
          color: errorColor,
          busy: _pending == 'delete',
          q: slot.q,
          r: slot.r,
          icon: 'assets/icons/actions/trash.svg',
        );
      default:
        return HexSlot(
          id: slot.id,
          title: slot.id,
          color: color,
          q: slot.q,
          r: slot.r,
        );
    }
  }

  Future<void> _tap(String id) async {
    switch (id) {
      case 'back':
        popOrHome(context);
      case 'error':
        setState(() => _open = true);
      case 'card':
        await _refresh();
      case 'sync':
        if (_syncUntil != null) return;
        await _sync();
      case 'delete':
        await _delete();
      case 'credentials':
        context.push('/registry/repo/${widget.uuid}/credentials');
      case 'branches':
        context.push('/registry/repo/${widget.uuid}/branches', extra: _repo);
      case 'versions':
        context.push('/registry/repo/${widget.uuid}/versions');
      case 'unit':
        if (AppScope.of(context).target?.signedIn != true) return;
        context.push('/units/new?repo=${widget.uuid}', extra: _repo);
    }
  }

  Future<void> _load() async {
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
      _open = false;
    });
    try {
      final repo = await model.readRepo(widget.uuid);
      if (!mounted) return;
      setState(() {
        _repo = repo;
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

  Future<void> _refresh() async {
    if (_pending != null || _loading) return;
    final model = AppScope.of(context);
    setState(() {
      _pending = 'card';
      _failure = null;
      _open = false;
    });
    try {
      final repo = await model.readRepo(widget.uuid);
      if (!mounted) return;
      setState(() {
        _repo = repo;
        _pending = null;
        _echo = HexEcho(ok: true);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pending = null;
        _failure = '$error';
        _echo = HexEcho(ok: false);
      });
    }
  }

  Future<void> _delete() async {
    if (_pending != null) return;
    final model = AppScope.of(context);
    setState(() {
      _pending = 'delete';
      _failure = null;
      _open = false;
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
      final done = _sawUpdating && !updating;
      if (updating) _sawUpdating = true;
      setState(() => _repo = repo);
      if (done || !DateTime.now().isBefore(until)) _finishWatch();
    } catch (_) {
      // One missed read should not end the minute.
    } finally {
      if (_syncUntil == until) _polling = false;
    }
  }

  Future<void> _sync() async {
    if (_pending != null || _syncUntil != null) return;
    final model = AppScope.of(context);
    setState(() {
      _pending = 'sync';
      _failure = null;
      _open = false;
    });
    try {
      await model.updateLocalRepo(widget.uuid);
      if (!mounted) return;
      _stopWatch();
      _syncUntil = DateTime.now().add(const Duration(minutes: 1));
      setState(() {
        _pending = null;
        _echo = HexEcho(ok: true);
      });
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tickWatch());
      _poll = Timer.periodic(const Duration(seconds: 10), (_) {
        unawaited(_pollRepo());
      });
      await _pollRepo();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pending = null;
        _failure = '$error';
        _echo = HexEcho(ok: false);
      });
    }
  }
}
