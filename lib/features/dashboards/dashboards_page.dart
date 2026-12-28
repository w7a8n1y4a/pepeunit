import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app_model.dart';
import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../hive/hint.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../paged_search.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import 'dashboard_thumbnail.dart';
import 'dashboard_transfer_dialogs.dart';
import 'dashboards_chrome.dart';

class DashboardsPage extends StatefulWidget {
  const DashboardsPage({required this.scope, super.key});

  final int scope;

  @override
  State<DashboardsPage> createState() => _DashboardsPageState();
}

class _DashboardsPageState extends State<DashboardsPage>
    with PagedSearch<DashboardsPage> {
  String _search = '';
  String _order = 'desc';
  var _count = 0;
  int? _deletionRevision;
  List<Dashboard> _dashboards = const [];
  bool _importing = false;
  String? _importFailure;

  @override
  int scopeOf(DashboardsPage widget) => widget.scope;

  Future<void> _rename(AppModel model, Dashboard dashboard) async {
    final session = DashboardTransferSession(model);
    final saved = await renameDashboardDialog(
      context,
      session: session,
      dashboard: dashboard,
      fromList: true,
    );
    if (!mounted || !session.current || saved == null) return;
    if (_search.trim().isNotEmpty) {
      retune();
    } else {
      setState(() {
        _dashboards = [
          for (final item in _dashboards)
            if (item.uuid == saved.uuid)
              item.copyWith(name: saved.name, revision: saved.revision)
            else
              item,
        ];
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = AppScope.of(context).dashboardDeletionRevision;
    final deleted = _deletionRevision != null && _deletionRevision != revision;
    if (deleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) retune();
      });
    }
    _deletionRevision = revision;
  }

  Future<void> _import(AppModel model, String language) async {
    if (_importing) return;
    final session = DashboardTransferSession(model);
    setState(() {
      _importing = true;
      _importFailure = null;
    });
    try {
      final file = await pickDashboardTransfer(model, language);
      if (file == null || !mounted) return;
      session.check();
      final imported = await importDashboardDialog(
        context,
        session: session,
        file: file,
        language: language,
      );
      if (imported == null || !mounted || !session.current) return;
      await context.push('/dashboards/${imported.uuid}');
      if (mounted) retune();
    } catch (error) {
      if (mounted && session.current) setState(() => _importFailure = '$error');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final limit = model.cappedLimit(catalogPageSize);
    final controlError = model.backgroundControlError;
    Widget importButton({bool compact = false}) => CatalogButton(
      label: localized(language, 'Импорт', 'Import'),
      icon: Icons.file_upload_outlined,
      hint: 'dashboard-import',
      iconOnly: compact,
      busy: _importing && (ModalRoute.isCurrentOf(context) ?? true),
      onPressed: _importing ? null : () => _import(model, language),
    );
    Widget createButton({bool compact = false}) => CatalogButton(
      label: localized(language, 'Добавить панель', 'Add dashboard'),
      icon: Icons.add,
      hint: 'catalog-create',
      iconOnly: compact,
      primary: true,
      onPressed: _importing
          ? null
          : () async {
              await context.push('/dashboards/new');
              if (mounted) retune();
            },
    );
    return CatalogPage(
      language: language,
      title: localized(language, 'Панели', 'Dashboards'),
      columnsForWidth: workspaceGridColumns,
      actions: [if (model.signedIn) importButton()],
      primaryAction: model.signedIn ? createButton() : null,
      compactActions: model.signedIn
          ? [importButton(compact: true), createButton(compact: true)]
          : null,
      search: CatalogSearchField(
        label: localized(language, 'Поиск по названию', 'Search by name'),
        value: _search,
        onChanged: (value) {
          _search = value;
          searchLater();
        },
      ),
      filters: [
        CatalogSort(
          language: language,
          order: _order,
          labelOf: (value) => dashboardOrderLabel(language, value),
          onChanged: (value) {
            if (_order == value) return;
            _order = value;
            retune();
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
      beforeResults: switch (_importFailure ?? controlError) {
        final error? => CatalogError(language: language, error: error),
        null => null,
      },
      retry: load,
      items: [
        for (final dashboard in _dashboards)
          _DashboardCard(
            key: ValueKey('dashboard:${dashboard.uuid}'),
            dashboard: dashboard,
            language: language,
            onRename:
                model.signedIn &&
                    model.dataPipeEnabled &&
                    !_importing &&
                    !loading
                ? () => _rename(model, dashboard)
                : null,
            onTap: () async {
              await context.push('/dashboards/${dashboard.uuid}');
              if (mounted) load();
            },
          ),
      ],
    );
  }

  @override
  Future<VoidCallback?> fetch(AppModel model) async {
    final target = model.target?.url;
    final deletionRevision = model.dashboardDeletionRevision;
    final page = await model.listDashboards(
      offset: offset,
      limit: model.cappedLimit(catalogPageSize),
      search: _search,
      order: _order,
    );
    if (target != model.target?.url ||
        deletionRevision != model.dashboardDeletionRevision) {
      return null;
    }
    return () {
      _dashboards = page.dashboards;
      _count = page.count;
    };
  }
}

class _DashboardCard extends CatalogCard {
  _DashboardCard({
    required Dashboard dashboard,
    required this.language,
    required this.onRename,
    required super.onTap,
    super.key,
  }) : super(
         title: dashboard.name,
         artwork: DashboardThumbnail(tiles: dashboard.preview),
         artworkAspectRatio: DashboardThumbnail.aspectRatio,
         hint: 'dashboard',
         location: '/dashboards/${dashboard.uuid}',
       );

  final String language;
  final VoidCallback? onRename;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      super.build(context),
      PositionedDirectional(
        top: 4,
        end: 4,
        child: CatalogButton(
          label: localized(language, 'Переименовать', 'Rename'),
          semanticLabel: localized(
            language,
            'Переименовать «$title»',
            'Rename “$title”',
          ),
          icon: Icons.drive_file_rename_outline,
          hint: 'dashboard-rename',
          iconOnly: true,
          onPressed: onRename,
        ),
      ),
    ],
  );
}

/// Name of a new dashboard. Created, it opens on its own card.
class DashboardCreatePage extends StatefulWidget {
  const DashboardCreatePage({super.key});

  @override
  State<DashboardCreatePage> createState() => _DashboardCreatePageState();
}

class _DashboardCreatePageState extends State<DashboardCreatePage> {
  final _name = TextEditingController();
  String? _failure;
  String? _issue;
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final label = localized(language, 'Имя', 'Name');
    return WorkspacePage(
      title: localized(language, 'Новая панель', 'New dashboard'),
      onBack: () => popOrHome(context),
      maxWidth: 700,
      child: WorkspaceSurface(
        padding: const EdgeInsets.all(16),
        child: Column(
          spacing: 14,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_failure case final failure?)
              CatalogError(language: language, error: failure),
            HintTarget(
              id: 'name',
              title: label,
              color: dashboardsColor,
              child: TextField(
                key: const ValueKey('dashboard-name'),
                controller: _name,
                enabled: !_busy,
                decoration: InputDecoration(
                  isCollapsed: false,
                  labelText: label,
                  contentPadding: const EdgeInsets.all(12),
                  errorText: _issue,
                  border: const OutlineInputBorder(),
                  enabledBorder: const OutlineInputBorder(
                    borderSide: BorderSide(color: workspaceBorder),
                  ),
                ),
                inputFormatters: [LengthLimitingTextInputFormatter(120)],
                onChanged: (_) {
                  if (_issue != null) setState(() => _issue = null);
                },
                onSubmitted: (_) => _create(),
                textInputAction: TextInputAction.done,
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            CatalogButton(
              label: localized(language, 'Создать панель', 'Create dashboard'),
              icon: Icons.add,
              hint: 'create',
              primary: true,
              onPressed: _busy ? null : _create,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _create() async {
    if (_busy) return;
    final model = AppScope.of(context);
    final name = _name.text.trim();
    if (!dashboardNameOk(name)) {
      setState(() {
        _issue = dashboardNameIssue(model.vault.language);
        _failure = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _issue = null;
      _failure = null;
    });
    try {
      final dashboard = await model.createDashboard(name);
      if (!mounted) return;
      context.pushReplacement('/dashboards/${dashboard.uuid}');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = dashboardNameFailure(error, model.vault.language);
      });
    }
  }
}
