import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../dashboards/dashboard.dart';
import '../../hive/hint.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/pick.dart';
import '../../units/unit.dart';
import '../workspace/catalog_page.dart';
import '../workspace/workspace_page.dart';
import '../units/units_chrome.dart';
import 'dashboard_page.dart';
import 'dashboards_chrome.dart';
import 'panel_creation_form.dart';

class PanelsPage extends StatelessWidget {
  const PanelsPage({required this.uuid, required this.scope, super.key});

  final String uuid;
  final int scope;

  @override
  Widget build(BuildContext context) => DashboardPage(uuid: uuid);
}

class PanelCreatePage extends StatelessWidget {
  const PanelCreatePage({required this.uuid, super.key});

  final String uuid;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final path = '/dashboards/$uuid';
    return WorkspacePage(
      title: localized(language, 'Новая визуализация', 'New panel'),
      maxWidth: 700,
      onBack: () => _back(context, path),
      child: PanelCreationForm(
        dashboardUuid: uuid,
        onCreated: (panel) =>
            context.pushReplacement('$path/panels/${panel.uuid}'),
      ),
    );
  }
}

class PanelNodesPage extends StatelessWidget {
  const PanelNodesPage({
    required this.dashboardUuid,
    required this.uuid,
    required this.scope,
    super.key,
  });

  final String dashboardUuid;
  final String uuid;
  final int scope;

  @override
  Widget build(BuildContext context) =>
      PanelPage(dashboardUuid: dashboardUuid, uuid: uuid);
}

class PanelPage extends StatefulWidget {
  const PanelPage({required this.dashboardUuid, required this.uuid, super.key});

  final String dashboardUuid;
  final String uuid;

  @override
  State<PanelPage> createState() => _PanelPageState();
}

class _PanelPageState extends State<PanelPage> {
  DashboardPanel? _panel;
  String? _draft;
  String? _failure;
  String? _pending;
  var _current = false;
  var _loading = true;
  var _confirmDelete = false;
  var _ticket = 0;
  final _form = GlobalKey();

  String get _dashboardPath => '/dashboards/${widget.dashboardUuid}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && !_current) _scheduleLoad();
    _current = current;
  }

  @override
  void didUpdateWidget(PanelPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uuid == widget.uuid &&
        oldWidget.dashboardUuid == widget.dashboardUuid) {
      return;
    }
    _ticket++;
    _panel = null;
    _draft = null;
    _pending = null;
    _confirmDelete = false;
    _loading = true;
    _scheduleLoad();
  }

  void _scheduleLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _current) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final panel = _panel;
    final limit = model.panelNodeLimit;
    final full = limit != null && (panel?.links.length ?? 0) >= limit;
    final busy = _pending != null;
    final addLabel = localized(language, 'Подключить узел', 'Connect a node');
    return WorkspacePage(
      title: panel?.title ?? localized(language, 'Визуализация', 'Panel'),
      subtitle: panel == null ? null : panelTypeLabel(panel.type),
      onBack: () => _back(context, _dashboardPath),
      actions: [
        CatalogButton(
          label: localized(language, 'Обновить', 'Refresh'),
          icon: Icons.refresh,
          hint: 'card',
          onPressed: busy || _loading ? null : _load,
        ),
      ],
      primaryAction: panel != null
          ? CatalogButton(
              label: addLabel,
              icon: Icons.add,
              hint: 'add',
              primary: true,
              onPressed:
                  busy ||
                      _draft != null ||
                      _loading ||
                      full ||
                      GoRouter.maybeOf(context) == null
                  ? null
                  : _chooseNode,
            )
          : null,
      child: Column(
        spacing: 14,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading || busy) const LinearProgressIndicator(minHeight: 2),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure),
          if (panel != null) ...[
            Text(
              localized(language, 'Входы и выходы', 'Inputs and outputs'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (full)
              Text(
                localized(
                  language,
                  'Достигнут предел инстанса: $limit узлов на визуализацию.',
                  'Instance limit reached: $limit nodes per panel.',
                ),
                style: const TextStyle(color: workspaceSecondary),
              ),
            if (_draft case final uuid?)
              PanelLinkForm(
                key: _form,
                panelUuid: widget.uuid,
                ioUuid: uuid,
                onLinked: _linked,
                onCancel: () => setState(() => _draft = null),
              ),
            if (panel.links.isEmpty && _draft == null)
              WorkspaceSurface(
                padding: const EdgeInsets.all(16),
                child: Text(
                  localized(language, 'Нет связанных узлов', 'No linked nodes'),
                ),
              ),
            if (panel.links.isNotEmpty)
              WorkspaceSurface(
                child: Column(
                  children: [
                    for (final (index, link) in panel.links.indexed) ...[
                      if (index > 0)
                        const Divider(height: 1, color: workspaceBorder),
                      _linkRow(link, language, busy),
                    ],
                  ],
                ),
              ),
            if (_confirmDelete)
              _deletePrompt(language)
            else
              Align(
                alignment: Alignment.centerRight,
                child: _danger(
                  localized(language, 'Удалить визуализацию', 'Delete panel'),
                  busy || _draft != null
                      ? null
                      : () => setState(() => _confirmDelete = true),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _linkRow(PanelLink link, String language, bool busy) {
    final remove = localized(language, 'Убрать связь', 'Remove link');
    return ListTile(
      leading: SvgPicture.asset(
        unitIoIcon(link.io.input),
        width: 23,
        height: 23,
      ),
      title: Text(link.io.topic),
      subtitle: Text(
        [
          link.unitName,
          unitIoTypeLabel(language, link.io.type),
          if (link.lastOnly)
            localized(language, 'Последнее значение', 'Last value'),
          if (link.asJson) 'JSON',
        ].join(' · '),
      ),
      trailing: CatalogButton(
        label: remove,
        hint: 'remove-link',
        icon: Icons.link_off,
        iconOnly: true,
        primary: true,
        danger: true,
        onPressed: busy || _draft != null ? null : () => _remove(link),
      ),
    );
  }

  Widget _danger(String label, VoidCallback? pressed) => CatalogButton(
    label: label,
    hint: 'delete',
    icon: Icons.delete_outline,
    primary: true,
    danger: true,
    onPressed: pressed,
  );

  Widget _deletePrompt(String language) => WorkspaceSurface(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          localized(language, 'Удалить визуализацию?', 'Delete this panel?'),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            CatalogButton(
              label: localized(language, 'Отмена', 'Cancel'),
              icon: Icons.close,
              hint: 'cancel',
              onPressed: _pending == null
                  ? () => setState(() => _confirmDelete = false)
                  : null,
            ),
            _danger(
              localized(language, 'Удалить', 'Delete'),
              _pending == null ? _delete : null,
            ),
          ],
        ),
      ],
    ),
  );

  Future<void> _chooseNode() async {
    final node = await openPick<String>(context, '/units/pick?nodes=1');
    if (!mounted || node == null) return;
    if (_panel?.links.any((link) => link.io.uuid == node) == true) {
      setState(
        () => _failure = const LocalFailure(
          'Узел уже подключён к этой визуализации.',
          'This node is already linked to the panel.',
        ).toString(),
      );
      return;
    }
    setState(() {
      _draft = node;
      _failure = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_form.currentContext case final form?) Scrollable.ensureVisible(form);
    });
  }

  void _linked() {
    setState(() => _draft = null);
    _load();
  }

  Future<void> _load() async {
    final model = AppScope.of(context);
    final ticket = ++_ticket;
    final uuid = widget.uuid;
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      if (!model.signedIn) throw model.notSignedIn;
      final panels = await model.dashboardPanels(widget.dashboardUuid);
      if (!mounted || ticket != _ticket) return;
      final panel = panels.where((panel) => panel.uuid == uuid).firstOrNull;
      if (panel == null) {
        throw const LocalFailure('Визуализация не найдена', 'Panel not found');
      }
      setState(() => _panel = panel);
    } catch (error) {
      if (mounted && ticket == _ticket) setState(() => _failure = '$error');
    } finally {
      if (mounted && ticket == _ticket) setState(() => _loading = false);
    }
  }

  Future<void> _remove(PanelLink link) async {
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    await _run('unlink', () async {
      await model.deletePanelLink(panelUuid: uuid, ioUuid: link.io.uuid);
      if (mounted && widget.uuid == uuid) await _load();
    });
  }

  Future<void> _delete() async {
    final model = AppScope.of(context);
    final uuid = widget.uuid;
    await _run('delete', () async {
      await model.deletePanel(uuid);
      if (mounted && widget.uuid == uuid) _back(context, _dashboardPath);
    });
  }

  Future<void> _run(String operation, Future<void> Function() action) async {
    if (_pending != null) return;
    final uuid = widget.uuid;
    setState(() {
      _pending = operation;
      _failure = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted && widget.uuid == uuid) setState(() => _failure = '$error');
    } finally {
      if (mounted && widget.uuid == uuid) setState(() => _pending = null);
    }
  }
}

class PanelNodeFormPage extends StatelessWidget {
  const PanelNodeFormPage({
    required this.panelUuid,
    required this.ioUuid,
    super.key,
  });

  final String panelUuid;
  final String ioUuid;

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    return WorkspacePage(
      title: localized(language, 'Подключить узел', 'Connect a node'),
      maxWidth: 700,
      onBack: () => _back(context, '/dashboards/search'),
      child: PanelLinkForm(
        panelUuid: panelUuid,
        ioUuid: ioUuid,
        onLinked: () => _back(context, '/dashboards/search'),
      ),
    );
  }
}

class PanelLinkForm extends StatefulWidget {
  const PanelLinkForm({
    required this.panelUuid,
    required this.ioUuid,
    required this.onLinked,
    this.onCancel,
    super.key,
  });

  final String panelUuid;
  final String ioUuid;
  final VoidCallback onLinked;
  final VoidCallback? onCancel;

  @override
  State<PanelLinkForm> createState() => _PanelLinkFormState();
}

class _PanelLinkFormState extends State<PanelLinkForm> {
  UnitIo? _io;
  var _last = false;
  var _json = false;
  String? _failure;
  var _loading = true;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = AppScope.of(context).vault.language;
    final io = _io;
    final ready = io != null && !_busy;
    return WorkspaceSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading || _busy) const LinearProgressIndicator(minHeight: 2),
          if (_failure case final failure?)
            CatalogError(language: language, error: failure),
          if (io != null)
            Text(
              '${io.topic} · ${unitIoTypeLabel(language, io.type)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          _option(
            'last',
            localized(language, 'Только последнее', 'Only last value'),
            _last,
            ready ? (value) => setState(() => _last = value) : null,
          ),
          _option(
            'json',
            localized(language, 'Значение как JSON', 'Value as JSON'),
            _json,
            ready ? (value) => setState(() => _json = value) : null,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CatalogButton(
                label: localized(language, 'Связать', 'Link'),
                icon: Icons.add_link,
                hint: 'create',
                primary: true,
                onPressed: ready ? _create : null,
              ),
              if (widget.onCancel != null)
                CatalogButton(
                  label: localized(language, 'Отмена', 'Cancel'),
                  icon: Icons.close,
                  hint: 'button-close',
                  onPressed: _busy ? null : widget.onCancel,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _option(
    String id,
    String label,
    bool value,
    ValueChanged<bool>? onChanged,
  ) => HintTarget(
    id: id,
    title: label,
    color: dashboardsColor,
    child: SwitchListTile(
      title: Text(label),
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
    ),
  );

  Future<void> _load() async {
    final model = AppScope.of(context);
    try {
      if (!model.signedIn) throw model.notSignedIn;
      final io = await model.readUnitIo(widget.ioUuid);
      if (mounted) setState(() => _io = io);
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    if (_busy || _io == null) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await AppScope.of(context).linkPanelIo(
        panelUuid: widget.panelUuid,
        ioUuid: widget.ioUuid,
        lastOnly: _last,
        asJson: _json,
      );
      if (mounted) widget.onLinked();
    } catch (error) {
      if (mounted) setState(() => _failure = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

void _back(BuildContext context, String fallback) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return;
  if (router.canPop()) {
    router.pop();
  } else {
    router.go(fallback);
  }
}
