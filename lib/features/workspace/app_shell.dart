import 'dart:async' show Timer, unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerSignalEvent;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../account/icon_file.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../client_version.dart';
import '../../hive/background.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../instances/network_view.dart';
import '../../locale/languages.dart';
import '../../navigation/browser_tab.dart';
import '../../navigation/escape.dart';
import '../../navigation/sections.dart';
import '../billing/metrics.dart';
import 'workspace_page.dart';
import 'workspace_selection.dart';

const workspaceSearchPath = '/search';
const _navigationIconSize = 24.0;

String workspaceSectionPath(String id) => switch (id) {
  'units' || 'registry' || 'dashboards' || 'peers' => '/$id/search',
  _ => '/$id',
};

// The router and restored navigation stacks must agree after a flag changes.
bool instanceRouteDisabled(AppModel model, Uri uri) =>
    switch (uri.pathSegments) {
      ['dashboards', ...] ||
      ['units', 'pipe', _, 'data'] ||
      ['units', _, 'io', _, 'pipe', ...] => !model.dataPipeEnabled,
      ['peers', 'track'] || ['peers', 'view', _] => model.federationDisabled,
      _ => false,
    };

class WorkspaceFullscreen extends InheritedWidget {
  const WorkspaceFullscreen({
    required this.active,
    required this.onChanged,
    required super.child,
    super.key,
  });

  final bool active;
  final ValueChanged<bool> onChanged;

  static WorkspaceFullscreen? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceFullscreen>();

  @override
  bool updateShouldNotify(WorkspaceFullscreen oldWidget) =>
      active != oldWidget.active;
}

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    required this.router,
    required this.child,
    this.background = false,
    this.replaceSearch,
    super.key,
  });

  final GoRouter router;
  final Widget child;
  final bool background;
  final bool Function()? replaceSearch;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  static const _dashboardGpuCacheBytes = 24 * 1024 * 1024;
  static const _defaultGpuCacheBytes = 256 * 1024 * 1024;

  var _drawerOpen = false;
  var _fullscreen = false;
  var _gpuCacheLimited = false;
  Timer? _balancePoll;
  (AppModel, String, String?, String?, bool)? _billingSession;
  final _scrollTargets = <ScrollController, ModalRoute<dynamic>?>{};

  GoRouter get router => widget.router;

  late Uri _location;

  bool get _viewingDashboard {
    if (const {
      '/peers/instance',
      '/peers/tune/resources',
    }.contains(_location.path)) {
      return true;
    }
    final segments = _location.pathSegments;
    return segments.length == 2 &&
        segments.first == 'dashboards' &&
        !const {'new', 'search'}.contains(segments[1]);
  }

  void _onSidebarWheel(PointerSignalEvent event) {
    for (final entry in _scrollTargets.entries) {
      if (entry.value?.isCurrent == false) continue;
      forwardWorkspaceWheel(entry.key, event);
      return;
    }
  }

  @override
  void initState() {
    super.initState();
    _location = _resolvedLocation;
    router.routerDelegate.addListener(_onRouteChanged);
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _limitGpuCache(_viewingDashboard);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final target = model.target;
    final session = model.vault.hasKey && model.balanceVisible && target != null
        ? (
            model,
            target.url,
            target.userUuid,
            target.token,
            model.billingEnabled,
          )
        : null;
    if (_billingSession == session) return;
    _billingSession = session;
    _balancePoll?.cancel();
    if (session != null) {
      unawaited(model.refreshBalance());
      _balancePoll = Timer.periodic(const Duration(minutes: 1), (_) {
        unawaited(model.refreshBalance());
      });
    }
  }

  @override
  void dispose() {
    _balancePoll?.cancel();
    router.routerDelegate.removeListener(_onRouteChanged);
    _limitGpuCache(false);
    super.dispose();
  }

  void _limitGpuCache(bool limited) {
    if (!kIsWeb || _gpuCacheLimited == limited) return;
    _gpuCacheLimited = limited;
    unawaited(
      SystemChannels.skia.invokeMethod<void>(
        'Skia.setResourceCacheMaxBytes',
        limited ? _dashboardGpuCacheBytes : _defaultGpuCacheBytes,
      ),
    );
  }

  Uri get _resolvedLocation =>
      router.routerDelegate.currentConfiguration.isEmpty
      ? router.routeInformationProvider.value.uri
      : router.state.uri;

  Uri get _topUri {
    final configuration = router.routerDelegate.currentConfiguration;
    final top = configuration.lastOrNull;
    return top is ImperativeRouteMatch ? top.matches.uri : configuration.uri;
  }

  bool _restricted(AppModel model) {
    final uri = _topUri;
    if (uri.path.isEmpty) return false;
    if (!model.vault.hasKey) return !guestPaths.contains(uri.path);
    return instanceRouteDisabled(model, uri);
  }

  void _onRouteChanged() {
    void update() {
      if (!mounted) return;
      final next = _resolvedLocation;
      if (_location != next) {
        setState(() {
          if (_location.path != next.path) _fullscreen = false;
          _location = next;
        });
        _limitGpuCache(_viewingDashboard);
      }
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
    if (_restricted(model)) {
      // The router can restore a pushed page without running its redirects.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _restricted(model)) router.go('/');
      });
    }
    final path = _location.path;
    final fullScreen = path == '/background-only';
    final readingDocs = path == '/library/docs';
    final showNavigation = !fullScreen && !_fullscreen;
    final workspace = LayoutBuilder(
      builder: (context, constraints) {
        final scale = workspaceLabelScale(context);
        final width = constraints.maxWidth / scale;
        final mobile = width < 760;
        final sidebarWidth = (width >= 1050 ? 232.0 : 192.0) * scale;
        void openSearch() => _search(model);
        return CallbackShortcuts(
          bindings: {
            if (model.vault.hasKey && showNavigation && !readingDocs) ...{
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
                  if (!mobile && showNavigation && !readingDocs)
                    WorkspaceWheelRegion(
                      onWheel: _onSidebarWheel,
                      child: SafeArea(
                        right: false,
                        minimum: const EdgeInsets.all(12),
                        child: SizedBox(
                          width: sidebarWidth,
                          child: WorkspaceSelection(
                            _WorkspaceSidebar(
                              location: _location,
                              onOpen: (next) => _open(model, next),
                              onSearch: openSearch,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        if (mobile && showNavigation)
                          IgnorePointer(
                            ignoring: _drawerOpen,
                            child: WorkspaceSelection(
                              _MobileBar(
                                onMenu: () => _drawer(model),
                                onSearch: openSearch,
                                onOpen: (next) => _open(model, next),
                              ),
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
                              child: WorkspaceScrollTargets(
                                _scrollTargets,
                                child: widget.child,
                              ),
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
    final content = widget.background
        ? Stack(
            fit: StackFit.expand,
            children: [
              HiveBackground(animated: !readingDocs && !_viewingDashboard),
              workspace,
            ],
          )
        : workspace;
    // The persistent navigation is outside the router's overlay.
    return WorkspaceFullscreen(
      active: _fullscreen,
      onChanged: (value) => setState(() => _fullscreen = value),
      child: Overlay.maybeOf(context) == null
          ? Overlay.wrap(child: content)
          : content,
    );
  }

  void _open(AppModel model, String next) {
    if (_location == Uri.parse(next)) return;
    while (model.pickOpen) {
      model.finishPick(null);
    }
    router.go(next);
  }

  void _search(AppModel model) {
    if (!model.vault.hasKey) return;
    if (_location.path == workspaceSearchPath || _drawerOpen) return;
    if (model.pickOpen || widget.replaceSearch?.call() == true) {
      _open(model, workspaceSearchPath);
    } else {
      router.push(workspaceSearchPath);
    }
  }

  Future<void> _drawer(AppModel model) async {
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
                width: 292 * workspaceLabelScale(dialog),
                child: Material(
                  type: MaterialType.transparency,
                  child: WorkspaceSelection(
                    _WorkspaceSidebar(
                      location: _location,
                      onClose: close,
                      onOpen: (next) {
                        close();
                        _open(model, next);
                      },
                      onSearch: () {
                        close();
                        _drawerOpen = false;
                        _search(model);
                      },
                    ),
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

class _WorkspaceSidebar extends StatelessWidget {
  const _WorkspaceSidebar({
    required this.location,
    required this.onOpen,
    required this.onSearch,
    this.onClose,
  });

  final Uri location;
  final ValueChanged<String> onOpen;
  final VoidCallback onSearch;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final path = location.path;
    final section = location.pathSegments.firstOrNull;
    final search = localized(language, 'Поиск по приложению', 'Search the app');
    final close = localized(language, 'Закрыть навигацию', 'Close navigation');
    final versionLabel = localized(
      language,
      'Версия клиента $clientVersion',
      'Client version $clientVersion',
    );
    void openAbout() => onOpen('/library/about');
    final target = model.target;
    final hasKey = model.vault.hasKey;
    final account = _accountLabel(model);
    final balance = hasKey ? model.currentBillingAccount : null;
    final pair = balance == null
        ? null
        : BalancePair(
            bonus: balance.bonus,
            main: balance.main,
            unit: model.vault.billingUnit,
            compact: true,
            textKey: const ValueKey('shell-balance'),
          );
    final favoriteOpen =
        target != null &&
        path == '/peers/instance' &&
        location.queryParameters['url'] == target.url;
    return WorkspaceSurface(
      opacity: onClose == null ? 0.88 : 0.97,
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final menu = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        'Pepeunit',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth / 2,
                    ),
                    child: HintTarget(
                      id: 'shell-version',
                      title: versionLabel,
                      color: hexMuted,
                      child: Semantics(
                        label: versionLabel,
                        button: true,
                        onTap: openAbout,
                        excludeSemantics: true,
                        child: TextButton(
                          key: const ValueKey('shell-version'),
                          onPressed: openAbout,
                          style: TextButton.styleFrom(
                            foregroundColor: workspaceSecondary,
                            textStyle: Theme.of(context).textTheme.bodySmall,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size(0, onClose == null ? 32 : 44),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            clientVersion,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onClose case final onClose?)
                    HintTarget(
                      id: 'shell-navigation',
                      title: close,
                      color: hexMuted,
                      child: IconButton(
                        tooltip: close,
                        onPressed: onClose,
                        icon: const Icon(
                          Icons.close,
                          size: _navigationIconSize,
                        ),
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
                  leading: const Icon(Icons.search, size: _navigationIconSize),
                  location: workspaceSearchPath,
                  selected: path == workspaceSearchPath,
                  onPressed: hasKey ? onSearch : null,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final item in menuSections)
                      if (item.id != 'people' &&
                          item.id != 'library' &&
                          (item.id != 'dashboards' || model.dataPipeEnabled))
                        _NavButton(
                          title: item.id == 'peers' && model.federationDisabled
                              ? localized(language, 'Инстансы', 'Instances')
                              : item.title(language),
                          hint: 'shell-section',
                          leading: _SvgIcon(item.icon),
                          accent: item.color,
                          location: workspaceSectionPath(item.id),
                          selected:
                              section == item.id &&
                              (item.id != 'peers' || !favoriteOpen),
                          trailing: item.id == 'alerts' && model.unreadCount > 0
                              ? _UnreadBadge(model.unreadCount)
                              : null,
                          onPressed:
                              menuSectionEnabled(
                                item.id,
                                hasKey: hasKey,
                                hasTarget: target != null,
                                signedIn: model.signedIn,
                              )
                              ? () => onOpen(workspaceSectionPath(item.id))
                              : null,
                        ),
                    for (final (label, icon, destination) in [
                      (
                        localized(language, 'Инструменты', 'Tools'),
                        Icons.build_outlined,
                        '/library/tools',
                      ),
                      (
                        localized(language, 'Документация', 'Documentation'),
                        Icons.article_outlined,
                        '/library/docs',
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
                        leading: Icon(icon, size: _navigationIconSize),
                        location: destination,
                        selected:
                            path == destination ||
                            path.startsWith('$destination/'),
                        onPressed:
                            destination == '/library/tools' &&
                                (!hasKey || target == null)
                            ? null
                            : () => onOpen(destination),
                      ),
                  ],
                ),
              ),
              const Divider(height: 12, color: workspaceBorder),
              _InstanceButton(
                model: model,
                selected: favoriteOpen,
                onOpen: onOpen,
              ),
              const Divider(height: 12, color: workspaceBorder),
              _NavButton(
                title: account,
                semanticLabel: [account, ?pair?.label(language)].join(' · '),
                balance: pair,
                hint: 'shell-account',
                location: '/people',
                leading: _AccountIcon(model: model),
                margin: const EdgeInsets.symmetric(vertical: 2),
                selected: section == 'people',
                trailing: hasKey
                    ? const Icon(Icons.chevron_right, size: 18)
                    : null,
                onPressed: () => onOpen('/people'),
              ),
            ],
          );
          final scale = workspaceLabelScale(context);
          if (constraints.maxHeight >= 270 * scale) return menu;
          return SingleChildScrollView(
            child: SizedBox(height: 320 * scale, child: menu),
          );
        },
      ),
    );
  }
}

class _MobileBar extends StatelessWidget {
  const _MobileBar({
    required this.onMenu,
    required this.onSearch,
    required this.onOpen,
  });

  final VoidCallback onMenu;
  final VoidCallback onSearch;
  final ValueChanged<String> onOpen;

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
              onPressed: model.vault.hasKey ? onSearch : null,
            ),
            Expanded(
              child: _InstanceButton(model: model, onOpen: onOpen),
            ),
            _BarButton(
              title: _accountLabel(model),
              hint: 'shell-account',
              icon: _AccountIcon(model: model),
              onPressed: () => onOpen('/people'),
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
  final VoidCallback? onPressed;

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

String _accountLabel(AppModel model) {
  final vault = model.vault;
  if (!vault.hasKey) {
    return localized(
      vault.language,
      'Вход и регистрация',
      'Login and registration',
    );
  }
  return vault.login.isNotEmpty
      ? vault.login
      : localized(vault.language, 'Аккаунт', 'Account');
}

class _AccountIcon extends StatelessWidget {
  const _AccountIcon({required this.model});

  final AppModel model;

  @override
  Widget build(BuildContext context) => _NavigationAvatar(
    image: model.vault.hasKey ? iconBytes(model.vault.iconPng) : null,
    fallback: 'assets/icons/sections/account.svg',
  );
}

class _InstanceButton extends StatelessWidget {
  const _InstanceButton({
    required this.model,
    required this.onOpen,
    this.selected = false,
  });

  final AppModel model;
  final ValueChanged<String> onOpen;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final language = model.vault.language;
    final hasKey = model.vault.hasKey;
    final url = hasKey ? model.target?.url : null;
    final choose = localized(language, 'Выбрать инстанс', 'Choose instance');
    final canOpenFavorite =
        url != null &&
        model.targetProfileFailure == null &&
        !model.targetProfilePending;
    final title = url == null ? choose : instanceHost(url);
    final destination = canOpenFavorite
        ? Uri(path: '/peers/instance', queryParameters: {'url': url}).toString()
        : workspaceSectionPath('peers');
    return _NavButton(
      key: const ValueKey('shell-instance'),
      title: title,
      semanticLabel: url != null && !canOpenFavorite ? choose : null,
      hint: 'shell-instance',
      leading: _NavigationAvatar(
        image: url == null ? null : model.iconOf(url),
        fallback: 'assets/icons/objects/instance.svg',
      ),
      trailing: canOpenFavorite
          ? null
          : Icon(
              url == null ? Icons.chevron_right : Icons.swap_horiz,
              size: 18,
            ),
      selected: selected && canOpenFavorite,
      location: destination,
      accent: sectionById('peers')!.color,
      onPressed: hasKey ? () => onOpen(destination) : null,
    );
  }
}

class _NavigationAvatar extends StatelessWidget {
  const _NavigationAvatar({required this.image, required this.fallback});

  final Uint8List? image;
  final String fallback;

  @override
  Widget build(BuildContext context) {
    final mark = _SvgIcon(fallback);
    final bytes = image;
    if (bytes == null) return mark;
    return ClipOval(
      child: Image.memory(
        bytes,
        width: _navigationIconSize,
        height: _navigationIconSize,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => mark,
      ),
    );
  }
}

class _SvgIcon extends StatelessWidget {
  const _SvgIcon(this.asset);

  final String asset;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    asset,
    width: _navigationIconSize,
    height: _navigationIconSize,
  );
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: _navigationIconSize,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: errorColor,
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$count',
            style: const TextStyle(
              color: sceneBackground,
              fontSize: 13,
              height: 1,
            ),
          ),
        ),
      ),
    ),
  );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.title,
    required this.hint,
    required this.leading,
    required this.onPressed,
    this.semanticLabel,
    this.balance,
    this.location,
    this.trailing,
    this.selected = false,
    this.accent = hexMuted,
    this.margin = EdgeInsets.zero,
    super.key,
  });

  final String title;
  final String hint;
  final String? semanticLabel;
  final BalancePair? balance;
  final String? location;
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
      child: BrowserTabTarget(
        location: onPressed == null ? null : location,
        child: HintTarget(
          id: hint,
          title: balance != null ? semanticLabel ?? title : title,
          color: accent,
          preferHintOnText: true,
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
                backgroundColor: selected
                    ? accent.withValues(alpha: 0.12)
                    : null,
                shape: BeveledRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                minimumSize: const Size.fromHeight(44),
                alignment: AlignmentDirectional.centerStart,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: balance == null
                  ? _row()
                  : LayoutBuilder(
                      builder: (context, bounds) {
                        final remaining =
                            bounds.maxWidth - _navigationIconSize - 8;
                        if (balance!.width(context) <= remaining * 1.12) {
                          return _row(subtitle: balance);
                        }
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 2,
                          children: [_row(), balance!],
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row({Widget? subtitle}) {
    final name = Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: title.contains(' ') ? 2 : 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing case final tail?) ...[const SizedBox(width: 4), tail],
      ],
    );
    return Row(
      spacing: 8,
      children: [
        Opacity(opacity: onPressed == null ? 0.38 : 0.92, child: leading),
        Expanded(
          child: subtitle == null
              ? name
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 2,
                  children: [name, subtitle],
                ),
        ),
      ],
    );
  }
}
