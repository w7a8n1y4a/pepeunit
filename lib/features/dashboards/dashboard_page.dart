import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../alerts/notice.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'dashboards_chrome.dart';
import 'panel_creation_form.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({required this.uuid, super.key});

  final String uuid;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Dashboard? _dashboard;
  List<DashboardPanel> _panels = const [];
  String? _pending;
  String? _failure;
  String? _panelFailure;
  var _loading = true;
  var _adding = false;
  var _wasCurrent = false;
  var _ticket = 0;
  late final _form = GlobalKey();

  String get _path => '/dashboards/${widget.uuid}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && !_wasCurrent) _scheduleLoad();
    _wasCurrent = current;
  }

  @override
  void didUpdateWidget(DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uuid == widget.uuid) return;
    _ticket++;
    _dashboard = null;
    _panels = const [];
    _pending = null;
    _failure = null;
    _panelFailure = null;
    _adding = false;
    _loading = true;
    _scheduleLoad();
  }

  void _scheduleLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _wasCurrent) _load();
    });
  }

  void _back() {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/dashboards/search');
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final dashboard = _dashboard;
    final busy = _pending != null;
    final failure =
        _failure ??
        (dashboard?.syncStatus == 'Error' ? dashboard?.syncError : null);
    final syncedAt = dashboard?.syncAt;
    return WorkspacePage(
      title: dashboard?.name ?? localized(language, 'Панель', 'Dashboard'),
      onBack: _back,
      actions: [
        CatalogButton(
          label: localized(language, 'Обновить', 'Refresh'),
          icon: Icons.refresh,
          hint: 'card',
          onPressed: busy || _loading ? null : _load,
        ),
        CatalogButton(
          label: localized(language, 'Отправить в Grafana', 'Send to Grafana'),
          icon: Icons.cloud_upload_outlined,
          hint: 'sync',
          onPressed: dashboard == null || busy || _loading ? null : _sync,
        ),
        CatalogButton(
          label: localized(language, 'Открыть в Grafana', 'Open in Grafana'),
          icon: Icons.open_in_new,
          hint: 'open',
          onPressed: dashboard?.opens != true || busy || _loading
              ? null
              : _openInGrafana,
        ),
      ],
      child: Column(
        spacing: 16,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading || busy) const LinearProgressIndicator(minHeight: 2),
          if (failure != null) CatalogError(language: language, error: failure),
          if (dashboard != null) ...[
            WorkspaceSurface(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 32,
                runSpacing: 14,
                children: [
                  _metric(
                    localized(language, 'Статус публикации', 'Publish status'),
                    dashboardStatusLabel(language, dashboard.syncStatus),
                    dashboardStatusColor(dashboard.syncStatus),
                  ),
                  _metric(
                    localized(language, 'Последняя отправка', 'Last publish'),
                    syncedAt == null
                        ? '—'
                        : noticeWhen(syncedAt, model.vault.timeZone),
                  ),
                  _metric(
                    'Grafana',
                    dashboard.version == null ? '—' : 'v${dashboard.version}',
                  ),
                ],
              ),
            ),
            _panelsSection(language),
            if (GoRouter.maybeOf(context) != null)
              Align(
                alignment: Alignment.centerRight,
                child: HintTarget(
                  id: 'delete',
                  title: localized(
                    language,
                    'Удалить панель',
                    'Delete dashboard',
                  ),
                  color: errorColor,
                  child: TextButton.icon(
                    onPressed: busy
                        ? null
                        : () => context.push('$_path/delete'),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(
                      localized(language, 'Удалить панель', 'Delete dashboard'),
                    ),
                    style: TextButton.styleFrom(foregroundColor: errorColor),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _metric(String label, String value, [Color? color]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 4,
    children: [
      Text(label, style: const TextStyle(color: workspaceSecondary)),
      Text(value, style: TextStyle(fontSize: 18, color: color)),
    ],
  );

  Widget _panelsSection(String language) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            localized(language, 'Визуализации', 'Panels'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          CatalogButton(
            label: localized(language, 'Добавить визуализацию', 'Add panel'),
            icon: Icons.add,
            hint: 'panels',
            primary: true,
            onPressed: _adding || _loading ? null : _addPanel,
          ),
        ],
      ),
      if (_adding)
        PanelCreationForm(
          key: _form,
          dashboardUuid: widget.uuid,
          onCancel: () => setState(() => _adding = false),
          onCreated: _addCreated,
        ),
      if (_panelFailure case final failure?)
        CatalogError(language: language, error: failure, retry: _load),
      if (_panels.isNotEmpty)
        WorkspaceSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, panel) in _panels.indexed) ...[
                if (index > 0) const Divider(height: 1, color: workspaceBorder),
                _panelRow(panel, language),
              ],
            ],
          ),
        )
      else if (!_loading && _panelFailure == null && !_adding)
        WorkspaceSurface(
          padding: const EdgeInsets.all(16),
          child: Text(localized(language, 'Нет визуализаций', 'No panels')),
        ),
    ],
  );

  Widget _panelRow(DashboardPanel panel, String language) => HintTarget(
    id: 'panel',
    title: panel.title,
    color: dashboardsColor,
    child: Material(
      type: MaterialType.transparency,
      child: ListTile(
        leading: SvgPicture.asset(
          'assets/icons/objects/brick.svg',
          width: 23,
          height: 23,
        ),
        title: Text(panel.title),
        subtitle: Text(
          '${panelTypeLabel(panel.type)} · ${localized(language, 'Узлов', 'Nodes')} ${panel.links.length}',
        ),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: GoRouter.maybeOf(context) == null
            ? null
            : () => context.push('$_path/panels/${panel.uuid}'),
      ),
    ),
  );

  void _addPanel() {
    setState(() => _adding = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_form.currentContext case final form?) Scrollable.ensureVisible(form);
    });
  }

  void _addCreated(DashboardPanel panel) {
    setState(() {
      _adding = false;
      _panels = [..._panels.where((item) => item.uuid != panel.uuid), panel];
    });
    if (GoRouter.maybeOf(context) != null) {
      context.push('$_path/panels/${panel.uuid}');
    }
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    final ticket = ++_ticket;
    if (!model.signedIn) {
      setState(() {
        _dashboard = null;
        _panels = const [];
        _loading = false;
        _failure = model.notSignedIn;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failure = null;
      _panelFailure = null;
    });
    try {
      final dashboard = await model.readDashboard(uuid);
      if (!mounted || ticket != _ticket) return;
      setState(() => _dashboard = dashboard);
      try {
        final panels = await model.dashboardPanels(uuid);
        if (!mounted || ticket != _ticket) return;
        setState(() => _panels = panels);
      } catch (error) {
        if (mounted && ticket == _ticket) {
          setState(() => _panelFailure = '$error');
        }
      }
    } catch (error) {
      if (mounted && ticket == _ticket) setState(() => _failure = '$error');
    } finally {
      if (mounted && ticket == _ticket) setState(() => _loading = false);
    }
  }

  Future<void> _sync() async {
    if (_pending != null) return;
    final uuid = widget.uuid;
    setState(() {
      _pending = 'sync';
      _failure = null;
    });
    try {
      final dashboard = await AppScope.of(context).syncDashboard(uuid);
      if (mounted && widget.uuid == uuid) {
        setState(() => _dashboard = dashboard);
      }
    } catch (error) {
      if (mounted && widget.uuid == uuid) setState(() => _failure = '$error');
    } finally {
      if (mounted && widget.uuid == uuid) setState(() => _pending = null);
    }
  }

  Future<void> _openInGrafana() async {
    final dashboard = _dashboard;
    if (_pending != null || dashboard == null || !dashboard.opens) return;
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    setState(() {
      _pending = 'open';
      _failure = null;
    });
    try {
      final uri = await model.dashboardUri(dashboard);
      if (mounted && widget.uuid == uuid) await model.openExternal(uri);
    } catch (error) {
      if (mounted && widget.uuid == uuid) setState(() => _failure = '$error');
    } finally {
      if (mounted && widget.uuid == uuid) setState(() => _pending = null);
    }
  }
}

class DashboardDeletePage extends StatefulWidget {
  const DashboardDeletePage({required this.uuid, super.key});

  final String uuid;

  @override
  State<DashboardDeletePage> createState() => _DashboardDeletePageState();
}

class _DashboardDeletePageState extends State<DashboardDeletePage> {
  String? _failure;
  var _busy = false;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final label = localized(language, 'Удалить панель', 'Delete dashboard');
    return WorkspacePage(
      title: label,
      onBack: _busy
          ? null
          : () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/dashboards/${widget.uuid}');
              }
            },
      maxWidth: 720,
      child: WorkspaceSurface(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 14,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localized(
                language,
                'Будут удалены панель, её визуализации и их связи с узлами.',
                'The dashboard, its panels, and their node links will be removed.',
              ),
            ),
            if (_failure case final failure?)
              CatalogError(language: language, error: failure),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            HintTarget(
              id: 'confirm',
              title: label,
              color: errorColor,
              child: OutlinedButton(
                onPressed: _busy ? null : _delete,
                style: OutlinedButton.styleFrom(foregroundColor: errorColor),
                child: Text(label),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await AppScope.of(context).deleteDashboard(widget.uuid);
      if (mounted) context.go('/dashboards/search');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = '$error';
      });
    }
  }
}
