import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../alerts/notice.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hint.dart';
import '../../instances/network_view.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../code/code_view.dart';
import '../line_input.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_selection.dart';
import 'alerts_chrome.dart';

class AlertsPage extends StatefulWidget {
  const AlertsPage({required this.scope, super.key});

  final int scope;

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  final _scroll = ScrollController();
  var _offset = 0;
  var _loading = true;
  var _refreshing = false;
  Timer? _poll;
  var _ticket = 0;
  String? _failure;
  String? _listFailure;
  (String?, String?, String, int, bool, bool, bool)? _source;
  final _reads = <String, Object>{};
  Object? _bulkRead;
  String? _detailFailure;
  Notice? _open;
  int _openIndex = 0;
  var _showFilters = false;
  String _search = '';
  final _typing = SearchDelay();
  _NoticeSearch? _archive;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && model.signedIn) {
      _poll ??= Timer.periodic(const Duration(seconds: 7), _refresh);
    } else {
      _poll?.cancel();
      _poll = null;
    }
    final source = (
      model.target?.url,
      model.target?.token,
      model.vault.language,
      model.noticeRevision,
      model.dataPipeEnabled,
      model.federationDisabled,
      model.billingSupported,
    );
    final old = _source;
    if (source == old) return;
    _source = source;
    if (old != null && (old.$1 != source.$1 || old.$2 != source.$2)) {
      _open = null;
      _reads.clear();
      _bulkRead = null;
      _detailFailure = null;
    }
    _resetSearch();
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(AlertsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope == widget.scope) return;
    _offset = 0;
    _scheduleLoad();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _poll?.cancel();
    _typing.dispose();
    super.dispose();
  }

  void _scheduleLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reload();
    });
  }

  void _refresh(Timer _) {
    if (_loading ||
        _refreshing ||
        _reads.isNotEmpty ||
        _bulkRead != null ||
        _archive != null) {
      return;
    }
    _load(background: true);
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final notice = _open;
    final showSettings =
        model.vault.hasKey && GoRouter.maybeOf(context) != null;
    Widget settingsButton({bool compact = false}) => CatalogButton(
      label: localized(language, 'Настройки уведомлений', 'Alert settings'),
      icon: Icons.settings_outlined,
      hint: 'settings',
      iconOnly: compact,
      onPressed: () => context.push('/people/settings/alerts'),
    );
    Widget readAllButton({bool compact = false}) => CatalogButton(
      label: localized(language, 'Прочитать все', 'Read all'),
      icon: Icons.done_all,
      hint: 'button-read-all',
      iconOnly: compact,
      primary: true,
      onPressed:
          _loading || _reads.isNotEmpty || _bulkRead != null || !model.signedIn
          ? null
          : _readAll,
    );
    return PopScope<Object?>(
      canPop: notice == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && notice != null) _closeNotice();
      },
      child: notice?.hasLog == true
          ? _details(model, notice!)
          : WorkspacePage(
              title: localized(language, 'Уведомления', 'Alerts'),
              maxWidth: 980,
              scrollable: false,
              contentController: _scroll,
              onBack: notice == null ? null : _closeNotice,
              actions: [if (showSettings) settingsButton()],
              primaryAction: readAllButton(),
              compactActions: [
                if (showSettings) settingsButton(compact: true),
                readAllButton(compact: true),
              ],
              child: _inbox(model),
            ),
    );
  }

  Widget _inbox(AppModel model) {
    final language = model.vault.language;
    final page = model.signedIn ? model.notices : null;
    final query = model.noticeQuery;
    final limit = _limit(model);
    final archive = _archive;
    final count = archive?.items.length ?? page?.count ?? 0;
    final items = [
      if (archive == null)
        ...?page?.items
      else
        ...archive.items.skip(_offset).take(limit),
    ];
    // Keep an expanded card visible after opening marks it as read.
    if (_open case final active?
        when !items.any((notice) => notice.uuid == active.uuid)) {
      items.insert(_openIndex.clamp(0, items.length), active);
    }
    final role = model.target?.role;
    model.alignNoticeTypes(role);
    final failure = _failure ?? _listFailure;
    CatalogButton filters({bool compact = false}) => CatalogButton(
      label: localized(language, 'Фильтры', 'Filters'),
      icon: Icons.tune,
      hint: 'catalog-filters',
      selected: _showFilters,
      iconOnly: compact,
      onPressed: () => setState(() => _showFilters = !_showFilters),
    );
    return ListView(
      key: const PageStorageKey('alert-inbox'),
      controller: _scroll,
      padding: EdgeInsets.zero,
      children: [
        CatalogToolbar(
          search: CatalogSearchField(
            label: localized(language, 'Поиск уведомлений', 'Search alerts'),
            value: _search,
            onChanged: _searchFor,
          ),
          controls: [filters()],
          compactControls: [filters(compact: true)],
          pagination: CatalogPagination(
            language: language,
            offset: _offset,
            limit: limit,
            count: count,
            exactCount: archive?.complete ?? true,
            busy: _loading,
            onStep: _step,
          ),
        ),
        if (_showFilters) ...[
          const SizedBox(height: 10),
          WorkspaceSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                CatalogFilterGroup(
                  label: localized(language, 'Статус', 'Status'),
                  choices: [
                    for (final read in noticeReads)
                      (
                        label: noticeReadLabel(language, read),
                        selected: query.read == read,
                        onTap: () => model.setNoticeRead(read),
                      ),
                  ],
                ),
                CatalogFilterGroup(
                  label: localized(
                    language,
                    'Тип уведомления',
                    'Notification type',
                  ),
                  choices: [
                    for (final type in model.availableNoticeTypes(role))
                      (
                        label: noticeTypeLabel(language, type),
                        selected: query.types.contains(type),
                        onTap: () => model.toggleNoticeType(type),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (failure != null) ...[
          CatalogError(language: language, error: failure, retry: _reload),
          const SizedBox(height: 10),
        ],
        if (items.isEmpty && !_loading && failure == null)
          WorkspaceSurface(
            padding: const EdgeInsets.all(16),
            child: Text(
              localized(language, 'Нет уведомлений', 'No notifications'),
            ),
          ),
        for (final (index, notice) in items.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _noticeCard(model, notice, index),
          ),
      ],
    );
  }

  Widget _noticeCard(AppModel model, Notice notice, int index) {
    final language = model.vault.language;
    final title = noticeTypeLabel(language, notice.type);
    final summary = noticeSummary(language, notice);
    final peer = notice.peer;
    final status = noticeStatusLabel(language, read: notice.isRead);
    final selected = notice.uuid == _open?.uuid;
    final text = selected ? _noticeText(notice) : '';
    void open() {
      if (selected) {
        _closeNotice();
      } else {
        _openIndex = index;
        _openNotice(notice);
      }
    }

    final headline = HintTarget(
      key: ValueKey('notice:${notice.uuid}'),
      id: 'notice',
      title: title,
      color: alertsColor,
      child: Semantics(
        label: title,
        value: status,
        hint: summary,
        selected: selected,
        button: true,
        onTap: open,
        excludeSemantics: true,
        child: Material(
          color: selected
              ? alertsColor.withValues(alpha: 0.13)
              : Colors.transparent,
          child: InkWell(
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  SvgPicture.asset(
                    noticeIcon(notice.type),
                    width: 23,
                    height: 23,
                    colorFilter: ColorFilter.mode(
                      notice.isRead ? workspaceSecondary : alertsColor,
                      BlendMode.srcIn,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: notice.isRead
                                ? workspaceSecondary
                                : Colors.white,
                          ),
                        ),
                        if (notice.unit case final unit?)
                          Text(
                            unit.name,
                            style: const TextStyle(color: workspaceSecondary),
                          ),
                        if (notice.unit == null &&
                            summary.isNotEmpty &&
                            (!selected || summary != text))
                          Text(
                            summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (notice.created.isNotEmpty)
                          Text(
                            noticeWhen(notice.created, model.vault.timeZone),
                            style: const TextStyle(
                              color: workspaceSecondary,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected
                        ? Icons.expand_less
                        : notice.isRead
                        ? Icons.expand_more
                        : Icons.circle,
                    size: notice.isRead || selected ? 18 : 8,
                    color: notice.isRead ? workspaceSecondary : alertsColor,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return WorkspaceSurface(
      color: selected ? alertsColor.withValues(alpha: .60) : workspaceBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          headline,
          if (selected)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Column(
                spacing: 10,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_reads.containsKey(notice.uuid))
                    const LinearProgressIndicator(minHeight: 2),
                  if (_detailFailure case final failure?)
                    CatalogError(
                      language: language,
                      error: failure,
                      retry: () => _openNotice(notice),
                    ),
                  if (text.isNotEmpty)
                    WorkspaceSelection(
                      Text(
                        text,
                        textScaler: codeTextScalerOf(context),
                        style: codeTextStyle(context, 13),
                        softWrap: true,
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (notice.repositoryUuid case final uuid?
                          when GoRouter.maybeOf(context) != null)
                        CatalogButton(
                          label: localized(
                            language,
                            'Открыть репозиторий',
                            'Open repository',
                          ),
                          hint: 'notification-repository',
                          icon: Icons.folder_outlined,
                          onPressed: () => context.push(
                            '/registry/repo/${Uri.encodeComponent(uuid)}',
                          ),
                        ),
                      if (notice.peerUuid case final uuid?
                          when model.federationApiAvailable &&
                              !model.federationDisabled &&
                              model.target?.managesPeers == true &&
                              GoRouter.maybeOf(context) != null)
                        CatalogButton(
                          label: localized(
                            language,
                            'Открыть инстанс',
                            'Open instance',
                          ),
                          hint: 'federation-peer',
                          icon: Icons.dns_outlined,
                          onPressed: () {
                            if (model.peerById(uuid) == null &&
                                !model.moderationBusy) {
                              unawaited(model.refreshFederation());
                            }
                            context.push(
                              '/peers/view/${Uri.encodeComponent(uuid)}',
                            );
                          },
                        ),
                      if (notice.type == 'FederationKeyMismatch' &&
                          !model.federationDisabled &&
                          model.target?.ownsInstance == true &&
                          GoRouter.maybeOf(context) != null)
                        CatalogButton(
                          label: localized(
                            language,
                            'Проверить инстанс',
                            'Review instance',
                          ),
                          hint: 'review-instance',
                          icon: Icons.verified_user_outlined,
                          onPressed: () {
                            final known = peer == null
                                ? null
                                : model.federationPeers
                                      .where(
                                        (entry) => peer.keyHash.isNotEmpty
                                            ? entry.keyHash == peer.keyHash
                                            : entry.url == peer.url,
                                      )
                                      .firstOrNull;
                            context.push(
                              known == null
                                  ? '/peers/search'
                                  : '/peers/view/${known.uuid}',
                            );
                          },
                        ),
                      if (notice.type == 'FederationLink' &&
                          GoRouter.maybeOf(context) != null)
                        CatalogButton(
                          label: localized(
                            language,
                            'Открыть связи',
                            'Open links',
                          ),
                          hint: 'notification-links',
                          icon: Icons.link,
                          onPressed: () => context.push(
                            notice.isPendingLink
                                ? '/links?status=Pending'
                                : '/links',
                          ),
                        ),
                      if (notice.unit case final unit?
                          when GoRouter.maybeOf(context) != null)
                        CatalogButton(
                          label: localized(
                            language,
                            'Открыть аппарат',
                            'Open device',
                          ),
                          icon: Icons.developer_board,
                          hint: 'notification-device',
                          onPressed: () => context.push(
                            '/units/${Uri.encodeComponent(unit.uuid)}',
                          ),
                        ),
                      if (text.isNotEmpty) _copyNotice(language, notice),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _detailTitle(String language, Notice notice) =>
      notice.hasLog && notice.type == 'IntegrationTests'
      ? localized(language, 'Результаты тестов', 'Test results')
      : noticeTypeLabel(language, notice.type);

  Widget _copyNotice(String language, Notice notice, {bool compact = false}) {
    final key = notice.exportKey;
    return CatalogButton(
      label: key == null
          ? localized(language, 'Скопировать', 'Copy')
          : localized(language, 'Скопировать ключ', 'Copy key'),
      icon: Icons.copy,
      hint: 'button-copy',
      iconOnly: compact,
      onPressed: () =>
          Clipboard.setData(ClipboardData(text: key ?? _noticeText(notice))),
    );
  }

  Widget _details(AppModel model, Notice notice) {
    final language = model.vault.language;
    return WorkspacePage(
      title: _detailTitle(language, notice),
      subtitle: noticeWhen(notice.created, model.vault.timeZone),
      onBack: _closeNotice,
      scrollable: false,
      actions: [_copyNotice(language, notice)],
      compactActions: [_copyNotice(language, notice, compact: true)],
      child: _readingPane(model, notice),
    );
  }

  String _noticeText(Notice notice) {
    if (notice.hasLog ||
        (notice.type == 'OwnerAnnouncement' && notice.bigText.isNotEmpty)) {
      return notice.bigText;
    }
    if (notice.exportKey case final key?
        when notice.bigText.trim().isNotEmpty) {
      return key;
    }
    if (notice.tableText.isNotEmpty) return notice.tableText;
    final language = AppScope.of(context).vault.language;
    final summary = noticeSummary(language, notice);
    if (notice.peer case final peer? when peer.keyHash.isNotEmpty) {
      return '$summary\n${peer.keyHash}';
    }
    return summary;
  }

  Widget _readingPane(AppModel model, Notice notice) {
    final language = model.vault.language;
    final text = _noticeText(notice);
    return WorkspaceSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (_reads.containsKey(notice.uuid))
            const LinearProgressIndicator(minHeight: 2),
          if (_detailFailure case final failure?)
            CatalogError(
              language: language,
              error: failure,
              retry: () => _openNotice(notice),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final layout = CodeLayout.of(
                  context,
                  text: text,
                  width: constraints.maxWidth - codeBarRoom,
                  fontSize: 13,
                );
                return CodeView(key: ValueKey(notice.uuid), layout: layout);
              },
            ),
          ),
        ],
      ),
    );
  }

  void _closeNotice() => setState(() {
    _open = null;
    _detailFailure = null;
  });

  Future<void> _openNotice(Notice notice) async {
    final mark =
        !notice.isRead && !_reads.containsKey(notice.uuid) && _bulkRead == null;
    final request = Object();
    setState(() {
      _open = notice;
      _detailFailure = null;
      if (mark) _reads[notice.uuid] = request;
    });
    if (!mark) return;
    final model = AppScope.of(context);
    try {
      await model.markNoticeRead(notice.uuid);
      if (!mounted || _reads[notice.uuid] != request) return;
      setState(() {
        _reads.remove(notice.uuid);
        if (_open?.uuid == notice.uuid) _open = notice.copyWith(isRead: true);
        if (_archive != null) _resetSearch();
      });
      if (_archive != null) await _reload();
    } catch (error) {
      if (!mounted || _reads[notice.uuid] != request) return;
      setState(() {
        _reads.remove(notice.uuid);
        if (_open?.uuid == notice.uuid) _detailFailure = '$error';
      });
    }
  }

  Future<void> _readAll() async {
    if (_loading || _reads.isNotEmpty || _bulkRead != null) return;
    final model = AppScope.of(context);
    final request = Object();
    setState(() {
      _bulkRead = request;
      _loading = true;
      _failure = null;
    });
    try {
      await model.markAllNoticesRead();
      if (!mounted || _bulkRead != request) return;
      setState(() {
        _bulkRead = null;
        _loading = false;
        _open = _open?.copyWith(isRead: true);
        if (_archive != null) _resetSearch();
      });
      await _reload();
    } catch (error) {
      if (!mounted || _bulkRead != request) return;
      setState(() {
        _bulkRead = null;
        _loading = false;
        _failure = '$error';
      });
    }
  }

  int _limit(AppModel model) => model.cappedLimit(catalogPageSize);

  void _step(int direction) {
    if (_loading) return;
    final model = AppScope.of(context);
    final count = _archive?.items.length ?? model.notices?.count ?? 0;
    final limit = _limit(model);
    final next = pageShift(
      direction: direction,
      offset: _offset,
      limit: limit,
      count: count,
      capacity: limit,
    );
    if (next == null) return;
    setState(() {
      _offset = next;
      _open = null;
      _detailFailure = null;
    });
    _reload();
  }

  void _searchFor(String value) {
    setState(() {
      _search = value;
      _open = null;
      _detailFailure = null;
      _resetSearch();
    });
    _typing.later(() {
      if (mounted) _reload();
    });
  }

  void _resetSearch() {
    final query = _search.trim().toLowerCase();
    _typing.cancel();
    _ticket++;
    _offset = 0;
    _loading = true;
    _failure = null;
    _listFailure = null;
    _archive = query.isEmpty ? null : _NoticeSearch(query);
  }

  Future<void> _reload() => switch (_archive) {
    final archive? => _loadArchive(archive),
    null => _load(),
  };

  Future<void> _loadArchive(_NoticeSearch archive) async {
    final ticket = ++_ticket;
    final model = AppScope.of(context);
    final limit = _limit(model);
    final batch = model.cappedLimit(100);
    final need = _offset + limit + 1;
    final language = model.vault.language;
    setState(() {
      _loading = true;
      _listFailure = null;
    });
    try {
      while (!archive.complete && archive.items.length < need) {
        final page = await model.listNotices(
          offset: archive.offset,
          limit: batch,
        );
        if (!mounted || ticket != _ticket) return;
        archive.offset += batch;
        archive.complete = page.items.isEmpty || archive.offset >= page.count;
        archive.items.addAll([
          for (final notice in page.items)
            if (archive.matches(language, notice) &&
                archive.seen.add(notice.uuid))
              notice,
        ]);
      }
      if (mounted && ticket == _ticket) setState(() => _loading = false);
    } catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        _loading = false;
        _listFailure = '$error';
      });
    }
  }

  Future<void> _load({bool background = false}) async {
    final ticket = ++_ticket;
    final model = AppScope.of(context);
    if (!model.signedIn) {
      setState(() {
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    if (background) {
      _refreshing = true;
    } else {
      setState(() {
        _loading = true;
        _listFailure = null;
        _failure = null;
      });
    }
    try {
      final limit = _limit(model);
      final fresh = await model.loadNotices(
        offset: _offset,
        limit: limit,
        background: background,
      );
      if (!mounted || ticket != _ticket) return;
      if (background && (_poll == null || _loading || _reads.isNotEmpty)) {
        return;
      }
      if (fresh && _offset > 0) {
        final count = model.notices?.count ?? 0;
        final last = count <= limit ? 0 : (count - 1) ~/ limit * limit;
        if (_offset > last) {
          setState(() => _offset = last);
          await _load(background: background);
          return;
        }
      }
      if (background && (!fresh || _listFailure == null)) return;
      setState(() {
        if (!background) _loading = false;
        if (fresh) {
          _listFailure = null;
        }
      });
    } catch (error) {
      if (!mounted || ticket != _ticket) return;
      setState(() {
        if (!background) _loading = false;
        _listFailure = '$error';
      });
    } finally {
      if (background) _refreshing = false;
    }
  }
}

class _NoticeSearch {
  _NoticeSearch(this.query);

  final String query;
  final items = <Notice>[];
  final seen = <String>{};
  var offset = 0;
  var complete = false;

  bool matches(String language, Notice notice) =>
      noticeTypeLabel(language, notice.type).toLowerCase().contains(query) ||
      notice.type.toLowerCase().contains(query) ||
      noticeSummary(language, notice).toLowerCase().contains(query) ||
      notice.smallText.toLowerCase().contains(query) ||
      (const {
            'ScanPeer',
            'ScanAllPeers',
            'FederationPending',
            'FederationKeyMismatch',
            'UpdateRepo',
            'UpdateAllRepos',
          }.contains(notice.type) &&
          notice.tableText.toLowerCase().contains(query)) ||
      (notice.unit?.name.toLowerCase().contains(query) ?? false);
}
