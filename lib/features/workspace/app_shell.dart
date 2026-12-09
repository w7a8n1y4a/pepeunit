import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../account/icon_file.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../instances/network_view.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/escape.dart';
import '../../navigation/sections.dart';
import 'workspace_page.dart';

const workspaceSearchPath = '/search';

String workspaceSectionPath(String id) => switch (id) {
  'units' || 'registry' || 'dashboards' || 'peers' => '/$id/search',
  _ => '/$id',
};

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.router,
    required this.child,
    this.confirmInstanceChange,
    this.replaceSearch,
    super.key,
  });

  final GoRouter router;
  final Widget child;
  final FutureOr<bool> Function()? confirmInstanceChange;
  final bool Function()? replaceSearch;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  var _drawerOpen = false;

  GoRouter get router => widget.router;

  late String _path;

  @override
  void initState() {
    super.initState();
    _path = _resolvedPath;
    router.routerDelegate.addListener(_onRouteChanged);
  }

  @override
  void dispose() {
    router.routerDelegate.removeListener(_onRouteChanged);
    super.dispose();
  }

  String get _resolvedPath {
    final configuration = router.routerDelegate.currentConfiguration;
    return configuration.isEmpty ? '/' : router.state.uri.path;
  }

  void _onRouteChanged() {
    void update() {
      if (!mounted) return;
      final next = _resolvedPath;
      if (_path != next) setState(() => _path = next);
    }

    // The delegate may update its route while the Router child is building.
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) => update());
    } else {
      update();
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final path = _path;
    final fullScreen = path == '/background-only' || path == '/library/docs';
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 760;
        final sidebarWidth = constraints.maxWidth >= 1050 ? 232.0 : 192.0;
        void openSearch() => _search(model, path);
        return CallbackShortcuts(
          bindings: {
            if (!fullScreen) ...{
              const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                  openSearch,
              const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
                  openSearch,
            },
          },
          child: Focus(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              resizeToAvoidBottomInset: false,
              body: Row(
                children: [
                  if (!mobile && !fullScreen)
                    SafeArea(
                      right: false,
                      minimum: const EdgeInsets.all(12),
                      child: SizedBox(
                        width: sidebarWidth,
                        child: _WorkspaceSidebar(
                          path: path,
                          onOpen: (next) => _open(model, path, next),
                          onSearch: openSearch,
                          onInstance: (url) => _select(model, path, url),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        if (mobile && !fullScreen)
                          IgnorePointer(
                            ignoring: _drawerOpen,
                            child: _MobileBar(
                              onMenu: () => _drawer(model, path),
                              onSearch: openSearch,
                              onInstance: () =>
                                  _drawer(model, path, instances: true),
                              onAccount: () => _open(model, path, '/people'),
                            ),
                          ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: fullScreen
                                  ? 0
                                  : MediaQuery.viewInsetsOf(context).bottom,
                            ),
                            child: MediaQuery.removeViewInsets(
                              context: context,
                              removeBottom: !fullScreen,
                              child: widget.child,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _open(AppModel model, String path, String next) {
    if (path == next) return;
    while (model.pickOpen) {
      model.finishPick(null);
    }
    router.go(next);
  }

  void _search(AppModel model, String path) {
    if (path == workspaceSearchPath || _drawerOpen) return;
    if (model.pickOpen || widget.replaceSearch?.call() == true) {
      _open(model, path, workspaceSearchPath);
    } else {
      router.push(workspaceSearchPath);
    }
  }

  Future<void> _select(AppModel model, String path, String url) async {
    if (model.target?.url == url) return;
    final confirm = widget.confirmInstanceChange;
    if (confirm != null && !await confirm()) return;
    if (!mounted) return;
    // Detail and form routes belong to the instance from which they opened.
    if (path != '/') _open(model, path, '/');
    try {
      await model.selectTarget(url);
    } catch (error) {
      final navigatorContext =
          router.routerDelegate.navigatorKey.currentContext;
      if (navigatorContext == null || !navigatorContext.mounted) return;
      final language = model.vault.language;
      ScaffoldMessenger.of(navigatorContext).showSnackBar(
        SnackBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          content: WorkspaceSurface(
            color: errorColor,
            padding: const EdgeInsets.all(12),
            child: Text(describeFailure('$error', language)),
          ),
        ),
      );
    }
  }

  Future<void> _drawer(
    AppModel model,
    String path, {
    bool instances = false,
  }) async {
    if (_drawerOpen) return;
    final navigatorContext = router.routerDelegate.navigatorKey.currentContext;
    if (navigatorContext == null) return;
    final language = model.vault.language;
    setState(() => _drawerOpen = true);
    await showGeneralDialog<void>(
      context: navigatorContext,
      barrierDismissible: true,
      barrierLabel: localized(
        language,
        'Закрыть навигацию',
        'Close navigation',
      ),
      barrierColor: Colors.black54,
      transitionDuration: Duration.zero,
      pageBuilder: (dialog, _, _) {
        void close() => Navigator.of(dialog).pop();
        return EscapeTarget(
          kind: EscapeKind.close,
          onEscape: close,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: SafeArea(
              minimum: const EdgeInsets.all(10),
              child: SizedBox(
                width: 292,
                child: Material(
                  type: MaterialType.transparency,
                  child: _WorkspaceSidebar(
                    path: path,
                    startWithInstances: instances,
                    onClose: close,
                    onOpen: (next) {
                      close();
                      _open(model, path, next);
                    },
                    onSearch: () {
                      close();
                      _drawerOpen = false;
                      _search(model, path);
                    },
                    onInstance: (url) {
                      close();
                      return _select(model, path, url);
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (mounted) setState(() => _drawerOpen = false);
  }
}

class _WorkspaceSidebar extends StatefulWidget {
  const _WorkspaceSidebar({
    required this.path,
    required this.onOpen,
    required this.onSearch,
    required this.onInstance,
    this.startWithInstances = false,
    this.onClose,
  });

  final String path;
  final ValueChanged<String> onOpen;
  final VoidCallback onSearch;
  final Future<void> Function(String) onInstance;
  final bool startWithInstances;
  final VoidCallback? onClose;

  @override
  State<_WorkspaceSidebar> createState() => _WorkspaceSidebarState();
}

class _WorkspaceSidebarState extends State<_WorkspaceSidebar> {
  late bool _instances = widget.startWithInstances;

  @override
  void didUpdateWidget(covariant _WorkspaceSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _instances = false;
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final section = Uri(path: widget.path).pathSegments.firstOrNull;
    final home = localized(language, 'Главная', 'Home');
    final search = localized(language, 'Поиск по приложению', 'Search the app');
    final close = localized(language, 'Закрыть навигацию', 'Close navigation');
    final target = model.target;
    final account = _accountLabel(model);
    return EscapeTarget(
      kind: EscapeKind.close,
      onEscape: _instances && widget.onClose == null
          ? () => setState(() => _instances = false)
          : null,
      child: WorkspaceSurface(
        opacity: widget.onClose == null ? 0.88 : 0.97,
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final menu = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          'Pepeunit',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    if (widget.onClose case final onClose?)
                      HintTarget(
                        id: 'shell-navigation',
                        title: close,
                        color: hexMuted,
                        child: IconButton(
                          tooltip: close,
                          onPressed: onClose,
                          icon: const Icon(Icons.close, size: 20),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                WorkspaceSurface(
                  opacity: 0.5,
                  child: _NavButton(
                    title: search,
                    hint: 'shell-search',
                    leading: const Icon(Icons.search, size: 18),
                    selected: widget.path == workspaceSearchPath,
                    onPressed: widget.onSearch,
                  ),
                ),
                const SizedBox(height: 8),
                _InstanceButton(
                  model: model,
                  expanded: _instances,
                  onPressed: () => setState(() => _instances = !_instances),
                ),
                const SizedBox(height: 6),
                const Divider(height: 12, color: workspaceBorder),
                Expanded(
                  child: _instances
                      ? _InstanceList(
                          model: model,
                          onSwitch: (url) {
                            setState(() => _instances = false);
                            widget.onInstance(url);
                          },
                          onOpen: widget.onOpen,
                        )
                      : ListView(
                          padding: EdgeInsets.zero,
                          children: [
                            _NavButton(
                              title: home,
                              hint: 'shell-section',
                              leading: const Icon(
                                Icons.home_outlined,
                                size: 20,
                              ),
                              selected: widget.path == '/',
                              onPressed: () => widget.onOpen('/'),
                            ),
                            for (final item in menuSections)
                              if (item.id != 'people' && item.id != 'library')
                                _NavButton(
                                  title: item.title(language),
                                  hint: 'shell-section',
                                  leading: _SvgIcon(item.icon),
                                  accent: item.color,
                                  selected: section == item.id,
                                  trailing:
                                      item.id == 'alerts' &&
                                          model.unreadCount > 0
                                      ? Text(
                                          '${model.unreadCount}',
                                          style: const TextStyle(fontSize: 12),
                                        )
                                      : null,
                                  onPressed:
                                      menuSectionEnabled(
                                        item.id,
                                        hasTarget: target != null,
                                        signedIn: model.signedIn,
                                        notifications: target?.notifications,
                                        grafana: target?.grafana,
                                      )
                                      ? () => widget.onOpen(
                                          workspaceSectionPath(item.id),
                                        )
                                      : null,
                                ),
                            for (final (label, icon, path) in [
                              (
                                localized(
                                  language,
                                  'Документация',
                                  'Documentation',
                                ),
                                Icons.article_outlined,
                                '/library/docs',
                              ),
                              (
                                localized(language, 'Инструменты', 'Tools'),
                                Icons.build_outlined,
                                '/library/tools',
                              ),
                              (
                                localized(language, 'О приложении', 'About'),
                                Icons.info_outline,
                                '/library/about',
                              ),
                            ])
                              _NavButton(
                                title: label,
                                hint: 'shell-section',
                                leading: Icon(icon, size: 19),
                                selected:
                                    widget.path == path ||
                                    widget.path.startsWith('$path/'),
                                onPressed: () => widget.onOpen(path),
                              ),
                          ],
                        ),
                ),
                const Divider(height: 12, color: workspaceBorder),
                _NavButton(
                  title: account,
                  semanticLabel: account,
                  hint: 'shell-account',
                  leading: _AccountIcon(model: model),
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  selected: section == 'people',
                  trailing: const Icon(Icons.chevron_right, size: 16),
                  onPressed: () => widget.onOpen('/people'),
                ),
              ],
            );
            if (constraints.maxHeight >= 240) return menu;
            return SingleChildScrollView(
              child: SizedBox(height: 320, child: menu),
            );
          },
        ),
      ),
    );
  }
}

class _MobileBar extends StatelessWidget {
  const _MobileBar({
    required this.onMenu,
    required this.onSearch,
    required this.onInstance,
    required this.onAccount,
  });

  final VoidCallback onMenu;
  final VoidCallback onSearch;
  final VoidCallback onInstance;
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    return SafeArea(
      bottom: false,
      minimum: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: WorkspaceSurface(
        opacity: 0.88,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          children: [
            _BarButton(
              title: localized(language, 'Навигация', 'Navigation'),
              hint: 'shell-navigation',
              icon: const Icon(Icons.menu),
              onPressed: onMenu,
            ),
            _BarButton(
              title: localized(
                language,
                'Поиск по приложению',
                'Search the app',
              ),
              hint: 'shell-search',
              icon: const Icon(Icons.search),
              onPressed: onSearch,
            ),
            Expanded(
              child: _InstanceButton(model: model, onPressed: onInstance),
            ),
            _BarButton(
              title: _accountLabel(model),
              hint: 'shell-account',
              icon: _AccountIcon(model: model),
              onPressed: onAccount,
            ),
          ],
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.title,
    required this.hint,
    required this.icon,
    required this.onPressed,
  });

  final String title;
  final String hint;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => HintTarget(
    id: hint,
    title: title,
    color: hexMuted,
    child: Semantics(
      label: title,
      container: true,
      child: IconButton(key: ValueKey(hint), onPressed: onPressed, icon: icon),
    ),
  );
}

String _accountLabel(AppModel model) =>
    model.vault.hasKey && model.vault.login.isNotEmpty
    ? model.vault.login
    : localized(model.vault.language, 'Аккаунт', 'Account');

class _AccountIcon extends StatelessWidget {
  const _AccountIcon({required this.model});

  final AppModel model;

  @override
  Widget build(BuildContext context) {
    final png = iconBytes(model.vault.iconPng);
    return png == null
        ? const _SvgIcon('assets/icons/sections/account.svg')
        : ClipOval(
            child: Image.memory(
              png,
              width: 24,
              height: 24,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const _SvgIcon('assets/icons/sections/account.svg'),
            ),
          );
  }
}

class _InstanceButton extends StatelessWidget {
  const _InstanceButton({
    required this.model,
    required this.onPressed,
    this.expanded = false,
  });

  final AppModel model;
  final VoidCallback onPressed;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final language = model.vault.language;
    final url = model.target?.url;
    final title = url == null
        ? localized(language, 'Выбрать инстанс', 'Choose instance')
        : instanceHost(url);
    return _NavButton(
      title: title,
      hint: 'shell-instance',
      leading: _InstanceIcon(model: model, url: url),
      trailing: Icon(
        expanded ? Icons.expand_less : Icons.expand_more,
        size: 18,
      ),
      onPressed: onPressed,
    );
  }
}

class _InstanceList extends StatelessWidget {
  const _InstanceList({
    required this.model,
    required this.onSwitch,
    required this.onOpen,
  });

  final AppModel model;
  final ValueChanged<String> onSwitch;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final language = model.vault.language;
    final current = model.target?.url;
    final urls = {
      ?current,
      ...model.visibleInstances(searched: false),
      for (final record in model.vault.instances)
        if (model.vault.admits(record.url)) record.url,
    };
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              for (final url in urls)
                _NavButton(
                  title: instanceHost(url),
                  hint: 'shell-instance-option',
                  leading: _InstanceIcon(model: model, url: url),
                  selected: current == url,
                  trailing: current == url
                      ? const Icon(Icons.check, size: 16)
                      : null,
                  onPressed: () => onSwitch(url),
                ),
            ],
          ),
        ),
        _NavButton(
          title: localized(language, 'Каталог инстансов', 'Instance directory'),
          hint: 'shell-section',
          leading: const _SvgIcon('assets/icons/sections/instances.svg'),
          onPressed: () => onOpen('/peers/search'),
        ),
      ],
    );
  }
}

class _InstanceIcon extends StatelessWidget {
  const _InstanceIcon({required this.model, this.url});

  final AppModel model;
  final String? url;

  @override
  Widget build(BuildContext context) {
    const fallback = _SvgIcon('assets/icons/objects/instance.svg');
    final url = this.url;
    final png = url == null ? null : model.iconOf(url);
    return png == null
        ? fallback
        : ClipOval(
            child: Image.memory(
              png,
              width: 20,
              height: 20,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
          );
  }
}

class _SvgIcon extends StatelessWidget {
  const _SvgIcon(this.asset);

  final String asset;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset(asset, width: 19, height: 19);
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.title,
    required this.hint,
    required this.leading,
    required this.onPressed,
    this.semanticLabel,
    this.trailing,
    this.selected = false,
    this.accent = hexMuted,
    this.margin = EdgeInsets.zero,
  });

  final String title;
  final String hint;
  final String? semanticLabel;
  final Widget leading;
  final VoidCallback? onPressed;
  final Widget? trailing;
  final bool selected;
  final Color accent;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : workspaceSecondary;
    return Padding(
      padding: margin,
      child: HintTarget(
        id: hint,
        title: title,
        color: accent,
        child: Semantics(
          selected: selected,
          label: semanticLabel,
          container: semanticLabel != null,
          excludeSemantics: semanticLabel != null,
          button: semanticLabel == null ? null : true,
          onTap: semanticLabel == null ? null : onPressed,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              foregroundColor: color,
              disabledForegroundColor: hexMuted.withValues(alpha: 0.57),
              backgroundColor: selected ? accent.withValues(alpha: 0.12) : null,
              shape: BeveledRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size.fromHeight(44),
              alignment: AlignmentDirectional.centerStart,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              children: [
                Opacity(
                  opacity: onPressed == null ? 0.38 : 0.92,
                  child: leading,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                if (trailing case final tail?) ...[
                  const SizedBox(width: 4),
                  tail,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
