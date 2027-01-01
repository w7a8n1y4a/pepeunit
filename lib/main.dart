import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

import 'account/vault_store.dart';
import 'app_model.dart';
import 'app_scope.dart';
import 'desktop/desktop_channel.dart';
import 'desktop/desktop_controls.dart';
import 'features/account/account_alerts_page.dart';
import 'features/account/account_login_page.dart';
import 'features/account/account_menu_page.dart';
import 'features/account/account_register_page.dart';
import 'features/account/account_settings_page.dart';
import 'features/account/desktop_settings_page.dart';
import 'features/alerts/alert_types_page.dart';
import 'features/alerts/alerts_page.dart';
import 'features/code/primary_text_selection.dart';
import 'features/dashboards/dashboard_page.dart';
import 'features/dashboards/dashboards_menu_page.dart';
import 'features/dashboards/dashboards_page.dart';
import 'features/federation/links_page.dart';
import 'features/federation/peer_page.dart';
import 'features/library/about_page.dart';
import 'features/library/docs_page.dart';
import 'features/library/tip_modal.dart';
import 'features/library/tools_page.dart';
import 'features/menu/placeholder_page.dart';
import 'features/network/instance_page.dart';
import 'features/network/instance_settings_page.dart';
import 'features/network/member_page.dart';
import 'features/network/setting_category_page.dart';
import 'features/network/network_add_page.dart';
import 'features/network/network_page.dart';
import 'features/network/network_search_page.dart';
import 'features/network/users_page.dart';
import 'features/registry/registry_create_page.dart';
import 'features/registry/registry_creds_page.dart';
import 'features/registry/registry_menu_page.dart';
import 'features/registry/registry_page.dart';
import 'features/registry/repo_page.dart';
import 'features/units/repository_tags_page.dart';
import 'features/units/name_pick_page.dart';
import 'features/units/unit_access_page.dart';
import 'features/units/unit_create_page.dart';
import 'features/units/unit_io_list_page.dart';
import 'features/units/unit_io_page.dart';
import 'features/units/unit_io_settings_page.dart';
import 'features/units/unit_links_page.dart';
import 'features/units/unit_pipe_pages.dart';
import 'features/units/unit_page.dart';
import 'features/units/unit_work_pages.dart';
import 'features/units/units_menu_page.dart';
import 'features/units/units_page.dart';
import 'features/workspace/app_shell.dart';
import 'features/workspace/entity_search_page.dart';
import 'features/workspace/workspace_page.dart';
import 'hive/browser_zoom.dart'
    if (dart.library.js_interop) 'hive/browser_zoom_web.dart';
import 'hive/grain.dart';
import 'hive/hex_order.dart';
import 'hive/hint.dart';
import 'hive/hex_scene.dart';
import 'hive/page_transition.dart';
import 'hive/scroll_behavior.dart';
import 'instances/instance.dart';
import 'instances/network_view.dart' show guestPaths;
import 'library/library.dart';
import 'locale/fonts.dart';
import 'locale/languages.dart';
import 'registry/registry_view.dart';
import 'registry/repo.dart';

const workspaceListScope = scaleTickMax;

String _unitViewLocation(GoRouterState state, UnitView view) => state.uri
    .replace(
      path: '/units/${state.pathParameters['uuid']}',
      queryParameters: {...state.uri.queryParametersAll, 'view': view.name},
    )
    .toString();

Future<void> main() async {
  // push and replace are how every screen opens. Without this the web
  // address stays on the page that was loaded first.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  if (!kIsWeb) {
    runApp(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: sceneBackground,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
  var step = 'start';
  try {
    final model = AppModel(store: PlatformVaultStore());
    step = 'account storage';
    await model
        .load(waitForNetwork: false)
        .timeout(const Duration(seconds: 15));
    step = 'library';
    await Library.instance.load().timeout(const Duration(seconds: 15));
    runApp(
      AppScope(
        model: model,
        child: PepeunitApp(desktop: isNativeDesktop),
      ),
    );
  } catch (error, stack) {
    // A screen with the cause is better than a splash that never ends.
    runApp(_BootFailure(step: step, error: error, stack: stack));
  }
}

class _BootFailure extends StatelessWidget {
  const _BootFailure({
    required this.step,
    required this.error,
    required this.stack,
  });

  final String step;
  final Object error;
  final StackTrace stack;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: sceneBackground,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: DefaultTextStyle(
              style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 14),
              child: Text('Start failed at: $step\n\n$error\n\n$stack'),
            ),
          ),
        ),
      ),
    );
  }
}

const pepeunitTooltipTheme = TooltipThemeData(
  decoration: ShapeDecoration(
    color: hexFill,
    shape: BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(6)),
      side: BorderSide(color: workspaceBorder),
    ),
  ),
  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
  textStyle: TextStyle(
    color: Colors.white,
    fontSize: 16,
    fontFamily: defaultFontFamily,
  ),
);

class PepeunitApp extends StatefulWidget {
  /// [background] is false in tests: the mosaic keeps a timer running.
  const PepeunitApp({this.background = true, this.desktop = false, super.key});

  final bool background;
  final bool desktop;

  @override
  State<PepeunitApp> createState() => _PepeunitAppState();
}

class _PepeunitAppState extends State<PepeunitApp> {
  DesktopControls? _desktop;
  VoidCallback? _stopBrowserZoom;
  final _pipeEditorExit = PipeEditorExit();

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _stopBrowserZoom = allowBrowserZoom(
        (position) =>
            WheelZoomRegion.hitTest(position, View.of(context).viewId),
      );
    }
    if (!widget.desktop) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = AppScope.of(context);
      _desktop = DesktopControls(model, () {
        if (!mounted) return;
        while (model.pickOpen) {
          model.finishPick(null);
        }
        _router.go(workspaceSectionPath('units'));
      })..start();
    });
  }

  late final GoRouter _router = GoRouter(
    redirect: (context, state) {
      if (guestPaths.contains(state.uri.path)) return null;
      final model = AppScope.of(context);
      if (!model.vault.hasKey) return '/people';
      return instanceRouteDisabled(model, state.uri) ? '/peers/search' : null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => workspaceSectionPath('peers')),
      GoRoute(
        path: '/search',
        builder: (context, state) => const EntitySearchPage(),
      ),
      // Only the scene under the router: the grain and the mosaic. Web only,
      // elsewhere the address leads home.
      GoRoute(
        path: '/background-only',
        redirect: (context, state) => kIsWeb ? null : '/',
        builder: (context, state) => const SizedBox.expand(),
      ),
      GoRoute(
        path: '/people',
        builder: (context, state) => const AccountMenuPage(),
        routes: [
          GoRoute(
            path: 'login',
            builder: (context, state) => const AccountLoginPage(),
          ),
          GoRoute(
            path: 'register',
            builder: (context, state) => const AccountRegisterPage(),
          ),
          GoRoute(
            path: 'settings',
            builder: (context, state) => const AccountSettingsPage(),
            routes: [
              GoRoute(
                path: 'alerts',
                builder: (context, state) => const AccountAlertsPage(),
              ),
              GoRoute(
                path: 'desktop',
                redirect: (_, _) => isNativeDesktop ? null : '/people/settings',
                builder: (context, state) => const DesktopSettingsPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/links',
        builder: (_, state) => LinksPage(
          topic: state.uri.queryParameters['topic'],
          status: state.uri.queryParameters['status'],
        ),
      ),
      GoRoute(
        path: '/peers',
        redirect: (_, state) =>
            state.uri.path == '/peers' ? '/peers/search' : null,
        // A system Back from a deep link reveals the parent without running
        // its redirect again.
        builder: (context, state) => state.uri.path == '/peers'
            ? const NetworkSearchPage(scope: workspaceListScope)
            : const NetworkPage(),
        routes: [
          GoRoute(
            path: 'view/:uuid',
            builder: (_, state) => PeerPage(
              key: ValueKey(state.pathParameters['uuid']),
              uuid: state.pathParameters['uuid']!,
            ),
          ),
          GoRoute(
            path: 'search',
            builder: (_, _) =>
                const NetworkSearchPage(scope: workspaceListScope),
          ),
          GoRoute(
            path: 'add',
            builder: (context, state) => const NetworkAddPage(),
          ),
          GoRoute(
            path: 'track',
            redirect: (context, _) {
              final model = AppScope.of(context);
              return model.canTrackPeer ? null : '/peers/search';
            },
            builder: (context, state) => const NetworkAddPage(track: true),
          ),
          GoRoute(
            path: 'instance',
            redirect: (_, state) {
              final query = state.uri.queryParameters;
              final raw = query['url'] ?? '';
              try {
                final url = canonicalInstanceUrl(raw);
                if (url == raw) return null;
                return state.uri
                    .replace(queryParameters: {...query, 'url': url})
                    .toString();
              } on Exception {
                return workspaceSectionPath('peers');
              }
            },
            builder: (context, state) => InstancePage(
              url: state.uri.queryParameters['url']!,
              initialSection:
                  state.uri.queryParameters['section'] ?? 'overview',
            ),
          ),
          GoRoute(
            path: 'users',
            builder: (context, state) => UsersPage(scope: workspaceListScope),
            routes: [
              GoRoute(
                path: 'member',
                builder: (context, state) =>
                    MemberPage(uuid: state.uri.queryParameters['uuid'] ?? ''),
              ),
            ],
          ),
          GoRoute(
            path: 'tune',
            builder: (context, state) => const InstanceTunePage(),
            routes: [
              GoRoute(
                path: 'resources',
                builder: (context, state) => InstancePage(
                  url: AppScope.of(context).target?.url ?? '',
                  initialSection: 'resources',
                ),
              ),
              GoRoute(
                path: ':category',
                builder: (context, state) => SettingCategoryPage(
                  categoryId: state.pathParameters['category']!,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/registry',
        redirect: (_, state) =>
            state.uri.path == '/registry' ? '/registry/search' : null,
        builder: (context, state) => const RegistryMenuPage(),
        routes: [
          GoRoute(
            path: 'search',
            builder: (context, state) =>
                RegistryPage(scope: workspaceListScope),
          ),
          GoRoute(
            path: 'new',
            builder: (context, state) => const RegistryCreatePage(),
            routes: [
              GoRoute(
                path: 'credentials',
                builder: (context, state) {
                  final draft = state.extra;
                  return RegistryCredsPage(
                    draft: draft is RepoCredsDraft
                        ? draft
                        : const RepoCredsDraft(),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'repo/:uuid',
            builder: (context, state) =>
                RepoPage(uuid: state.pathParameters['uuid']!),
            routes: [
              GoRoute(
                path: 'credentials',
                builder: (context, state) => RepoPage(
                  uuid: state.pathParameters['uuid']!,
                  showCredentials: true,
                ),
              ),
              GoRoute(
                path: 'versions',
                builder: (context, state) => RepoPage(
                  uuid: state.pathParameters['uuid']!,
                  initialBranch: state.uri.queryParameters['branch'],
                ),
              ),
              GoRoute(
                path: 'branches',
                builder: (context, state) =>
                    RepoPage(uuid: state.pathParameters['uuid']!),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/alerts',
        builder: (context, state) => AlertsPage(scope: workspaceListScope),
        routes: [
          GoRoute(
            path: 'types',
            builder: (context, state) => const AlertTypesPage(),
          ),
        ],
      ),
      GoRoute(
        path: '/units',
        redirect: (_, state) =>
            state.uri.path == '/units' ? '/units/search' : null,
        builder: (context, state) => const UnitsMenuPage(),
        routes: [
          GoRoute(
            path: 'search',
            builder: (context, state) => UnitsPage(scope: workspaceListScope),
          ),
          GoRoute(
            path: 'pick',
            builder: (context, state) => UnitsPage(
              scope: workspaceListScope,
              pick: true,
              outputsOnly: state.uri.queryParameters['outputs'] == '1',
              anyNode: state.uri.queryParameters['nodes'] == '1',
            ),
          ),
          GoRoute(
            path: 'pick-user',
            builder: (context, state) =>
                UsersPage(scope: workspaceListScope, pick: true),
          ),
          GoRoute(
            path: 'outputs',
            builder: (context, state) => UnitIoListPage(
              uuid: state.uri.queryParameters['unit'] ?? '',
              scope: workspaceListScope,
              pickOutput: true,
              anyNode: state.uri.queryParameters['nodes'] == '1',
            ),
          ),
          GoRoute(
            path: 'access/kind',
            redirect: (context, state) =>
                AppScope.of(context).federationApiAvailable
                ? '/units/search'
                : null,
            builder: (context, state) => const AccessKindPage(),
          ),
          GoRoute(
            path: 'pipe/:uuid/data',
            builder: (context, state) => UnitPipeDataPage(
              uuid: state.pathParameters['uuid']!,
              scope: workspaceListScope,
              initialType: state.uri.queryParameters['type'],
            ),
          ),
          GoRoute(
            path: 'new',
            builder: (context, state) => UnitCreatePage(
              repoUuid: state.uri.queryParameters['repo'] ?? '',
              repo: state.extra is RegistryRepo
                  ? state.extra as RegistryRepo
                  : null,
            ),
            routes: [
              GoRoute(
                path: 'repo',
                builder: (context, state) =>
                    RegistryPage(scope: workspaceListScope, forUnit: true),
              ),
              GoRoute(
                path: 'branch',
                builder: (context, state) {
                  final repo = state.uri.queryParameters['repo'] ?? '';
                  return NamePickPage(
                    title: localized(
                      AppScope.of(context).vault.language,
                      'Ветка',
                      'Branch',
                    ),
                    scope: workspaceListScope,
                    path: '/units/new/branch?repo=$repo',
                    load: () async {
                      final read = await AppScope.of(context).readRepo(repo);
                      return [
                        for (final name in read.branches)
                          (id: name, label: name),
                      ];
                    },
                  );
                },
              ),
              GoRoute(
                path: 'versions',
                builder: (context, state) {
                  final query = state.uri.queryParameters;
                  return RepositoryTagsPage(
                    repoUuid: query['repo'] ?? '',
                    branch: query['branch'],
                    pick: true,
                    path: state.uri
                        .replace(
                          queryParameters: {
                            'repo': query['repo'] ?? '',
                            'branch': ?query['branch'],
                          },
                        )
                        .toString(),
                    scope: workspaceListScope,
                  );
                },
              ),
              GoRoute(
                path: 'updates',
                builder: (context, state) {
                  final query = state.uri.queryParameters;
                  String? kept(String key) {
                    final value = query[key];
                    if (value == null || value.isEmpty) return null;
                    return value;
                  }

                  return UnitUpdatesPage(
                    repoUuid: query['repo'] ?? '',
                    branch: query['branch'] ?? '',
                    auto: query['auto'] == null || query['auto'] == '1',
                    tag: kept('tag'),
                    tagUuid: kept('tag_uuid'),
                    asset: kept('asset'),
                  );
                },
              ),
              GoRoute(
                path: 'asset',
                builder: (context, state) {
                  final repo = state.uri.queryParameters['repo'] ?? '';
                  final branch = state.uri.queryParameters['branch'] ?? '';
                  final tagUuid = state.uri.queryParameters['tag_uuid'];
                  final language = AppScope.of(context).vault.language;
                  return NamePickPage(
                    title: localized(
                      language,
                      'Выбрать файл релиза',
                      'Choose release asset',
                    ),
                    icon: 'assets/icons/objects/file.svg',
                    paged: true,
                    scope: workspaceListScope,
                    path: state.uri
                        .replace(
                          queryParameters: {
                            'repo': repo,
                            'branch': branch,
                            'tag_uuid': ?tagUuid,
                          },
                        )
                        .toString(),
                    load: () async {
                      final rows = await AppScope.of(
                        context,
                      ).firmwareAssets(repo, branch: branch, tagUuid: tagUuid);
                      return [
                        if (tagUuid != null)
                          (
                            id: '',
                            label: localized(
                              language,
                              'Без файла релиза',
                              'No release asset',
                            ),
                          ),
                        for (final name in rows) (id: name, label: name),
                      ];
                    },
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: ':uuid',
            builder: (context, state) => UnitPage(
              uuid: state.pathParameters['uuid']!,
              initialView: UnitView.fromQuery(
                state.uri.queryParameters['view'],
              ),
            ),
            routes: [
              GoRoute(
                path: 'settings',
                redirect: (_, state) =>
                    _unitViewLocation(state, UnitView.settings),
              ),
              GoRoute(
                path: 'installation',
                redirect: (_, state) =>
                    _unitViewLocation(state, UnitView.installation),
              ),
              GoRoute(
                path: 'commands',
                redirect: (_, state) =>
                    _unitViewLocation(state, UnitView.commands),
              ),
              GoRoute(
                path: 'work',
                redirect: (_, state) => state.uri.path == state.matchedLocation
                    ? _unitViewLocation(state, UnitView.logs)
                    : null,
                routes: [
                  GoRoute(
                    path: 'files',
                    redirect: (_, state) =>
                        _unitViewLocation(state, UnitView.installation),
                  ),
                  GoRoute(
                    path: 'delete',
                    builder: (context, state) =>
                        UnitDeletePage(uuid: state.pathParameters['uuid']!),
                  ),
                ],
              ),
              GoRoute(
                path: 'access',
                redirect: (context, state) =>
                    AppScope.of(context).federationApiAvailable
                    ? '/units/${state.pathParameters['uuid']}'
                    : null,
                builder: (context, state) => AccessPage(
                  resourceUuid: state.pathParameters['uuid']!,
                  resourceType: 'Unit',
                  scope: workspaceListScope,
                  path: '/units/${state.pathParameters['uuid']}/access',
                ),
              ),
              GoRoute(
                path: 'io',
                redirect: (_, state) => state.uri.path == state.matchedLocation
                    ? _unitViewLocation(state, UnitView.io)
                    : null,
                routes: [
                  GoRoute(
                    path: ':io',
                    onExit: (_, state) =>
                        _pipeEditorExit.confirmRoute(state.pageKey),
                    builder: (context, state) => UnitIoPage(
                      unitUuid: state.pathParameters['uuid']!,
                      uuid: state.pathParameters['io']!,
                      openPipe: state.uri.queryParameters['view'] == 'pipe',
                      editorExit: _pipeEditorExit,
                      editorRouteKey: state.pageKey,
                    ),
                    routes: [
                      GoRoute(
                        path: 'settings',
                        builder: (context, state) => UnitIoSettingsPage(
                          uuid: state.pathParameters['io']!,
                        ),
                      ),
                      GoRoute(
                        path: 'links',
                        redirect: (context, state) =>
                            AppScope.of(context).federationApiAvailable
                            ? '/links?topic=${Uri.encodeQueryComponent(state.pathParameters['io']!)}'
                            : null,
                        builder: (context, state) => UnitLinksPage(
                          key: ValueKey(state.pathParameters['io']),
                          unitUuid: state.pathParameters['uuid']!,
                          uuid: state.pathParameters['io']!,
                        ),
                      ),
                      GoRoute(
                        path: 'pipe',
                        builder: (context, state) =>
                            UnitPipePage(uuid: state.pathParameters['io']!),
                        routes: [
                          GoRoute(
                            path: 'editor',
                            onExit: (_, state) =>
                                _pipeEditorExit.confirmRoute(state.pageKey),
                            builder: (context, state) {
                              final uuid = state.pathParameters['io']!;
                              return UnitPipeEditorPage(
                                key: ValueKey(uuid),
                                uuid: uuid,
                                exit: _pipeEditorExit,
                                routeKey: state.pageKey,
                              );
                            },
                          ),
                        ],
                      ),
                      GoRoute(
                        path: 'access',
                        redirect: (context, state) =>
                            AppScope.of(context).federationApiAvailable
                            ? '/units/${state.pathParameters['uuid']}/io/${state.pathParameters['io']}'
                            : null,
                        builder: (context, state) => AccessPage(
                          resourceUuid: state.pathParameters['io']!,
                          resourceType: 'UnitIO',
                          scope: workspaceListScope,
                          path:
                              '/units/${state.pathParameters['uuid']}/io/${state.pathParameters['io']}/access',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/dashboards',
        redirect: (_, state) =>
            state.uri.path == '/dashboards' ? '/dashboards/search' : null,
        builder: (context, state) => const DashboardsMenuPage(),
        routes: [
          GoRoute(
            path: 'search',
            builder: (context, state) =>
                DashboardsPage(scope: workspaceListScope),
          ),
          GoRoute(
            path: 'new',
            builder: (context, state) => const DashboardCreatePage(),
          ),
          GoRoute(
            path: ':uuid',
            builder: (context, state) => DashboardPage(
              uuid: state.pathParameters['uuid']!,
              tileUuid: state.uri.queryParameters['tile'],
            ),
            routes: [
              GoRoute(
                path: 'delete',
                builder: (context, state) =>
                    DashboardDeletePage(uuid: state.pathParameters['uuid']!),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/library',
        redirect: (_, state) =>
            state.uri.path == '/library' ? '/library/about' : null,
        routes: [
          GoRoute(
            path: 'about',
            builder: (context, state) => AboutPage(
              showSupport: state.uri.queryParameters['section'] == 'support',
            ),
            routes: [
              GoRoute(path: 'apps', redirect: (_, _) => '/library/about'),
              GoRoute(path: 'social', redirect: (_, _) => '/library/about'),
              GoRoute(
                path: 'support',
                redirect: (_, _) => '/library/about?section=support',
              ),
            ],
          ),
          GoRoute(
            path: 'tools',
            redirect: (context, _) =>
                AppScope.of(context).target == null ? '/peers/search' : null,
            builder: (context, state) => const ToolsPage(),
          ),
          GoRoute(
            path: 'docs',
            builder: (context, state) => DocsPage(
              doc: state.uri.queryParameters['doc'],
              anchor: state.uri.queryParameters['anchor'],
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/:section',
        builder: (context, state) =>
            PlaceholderPage(sectionId: state.pathParameters['section']!),
      ),
    ],
  );

  @override
  void dispose() {
    _stopBrowserZoom?.call();
    _desktop?.dispose();
    _router.dispose();
    super.dispose();
  }

  /// The route pattern of the screen the cell [context] stands on. The
  /// router's own `fullPath` skips a screen opened by `push`, so it names
  /// the screen below; the state of the cell's own route does not. A cell
  /// outside any route, such as one in a dialog, falls back to the router.
  String _screenPath(BuildContext context) {
    try {
      return GoRouterState.of(context).fullPath ?? '';
    } catch (_) {
      final configuration = _router.routerDelegate.currentConfiguration;
      return configuration.isEmpty ? '' : (_router.state.fullPath ?? '');
    }
  }

  /// The tip file of a cell on the screen that is open now, or null.
  String? _tipKey(BuildContext context, String id) {
    final library = Library.instance;
    if (!library.ready) return null;
    final language = AppScope.of(context).vault.language;
    final screen = tipScreenOf(_screenPath(context));
    return library.tipKey(language, screen, id);
  }

  Future<void> _openTip(
    BuildContext context,
    String id,
    String title,
    Color color,
  ) async {
    final key = _tipKey(context, id);
    if (key == null) return;
    final language = AppScope.of(context).vault.language;
    final library = Library.instance;
    final text = await library.text(key);
    final tree = await library.docs(language);
    if (!context.mounted) return;
    final dialogContext = Navigator.maybeOf(context) == null
        ? _router.routerDelegate.navigatorKey.currentContext
        : context;
    if (dialogContext == null) return;
    await showGeneralDialog<void>(
      context: dialogContext,
      barrierDismissible: true,
      barrierLabel: localized(language, 'Закрыть подсказку', 'Close the tip'),
      barrierColor: const Color(0x00000000),
      pageBuilder: (dialog, _, _) => Material(
        type: MaterialType.transparency,
        child: TipModal(
          title: title,
          color: color,
          source: text,
          docs: tree,
          onClose: () => Navigator.of(dialog).pop(),
        ),
      ),
    );
  }

  String? _family;
  late Widget _client;

  @override
  Widget build(BuildContext context) {
    final family = fontFamily(AppScope.of(context).vault.font);
    if (_family != family) {
      _family = family;
      _client = ClientFont(family: family, child: _materialApp(family));
    }
    return _client;
  }

  Widget _materialApp(String family) {
    return MaterialApp.router(
      themeAnimationDuration: Duration.zero,
      title: 'Pepeunit',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const UniformScrollBehavior(),
      theme: ThemeData(
        brightness: Brightness.dark,
        splashFactory: InkRipple.splashFactory,
        fontFamily: family,
        // Material reads these from the platform: a compact density on the
        // desktop, tap targets that shrink there, the text geometry of the
        // system font. One fixed value each keeps the screens the same.
        visualDensity: VisualDensity.standard,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        typography: Typography.material2021(platform: TargetPlatform.android),
        pageTransitionsTheme: PageTransitionsTheme(
          builders: {
            for (final platform in TargetPlatform.values)
              platform: InstantPageTransitions(),
          },
        ),
        scaffoldBackgroundColor: sceneBackground,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF78D1EF),
          surface: sceneBackground,
          onSurface: Color(0xFFFFFFFF),
        ),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(fontSize: 18),
          bodyMedium: TextStyle(
            color: Color(0xFFFFFFFF),
            fontSize: 17,
            height: 1.3,
          ),
          bodySmall: TextStyle(fontSize: 14),
          labelLarge: TextStyle(fontSize: 18, height: 1.15),
          titleSmall: TextStyle(fontSize: 16),
          titleMedium: TextStyle(color: Color(0xFFFFFFFF), fontSize: 20),
          headlineSmall: TextStyle(color: Color(0xFFFFFFFF), fontSize: 30),
        ),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: Color(0xFF78D1EF),
          selectionColor: Color(0x665AC7EF),
          selectionHandleColor: Color(0xFF78D1EF),
        ),
        dividerTheme: const DividerThemeData(color: workspaceBorder),
        tooltipTheme: pepeunitTooltipTheme.copyWith(
          textStyle: pepeunitTooltipTheme.textStyle!.copyWith(
            fontFamily: family,
          ),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: false,
          isDense: true,
          isCollapsed: true,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
        ),
      ),
      routerConfig: _router,
      builder: (context, child) => HintHost(
        has: (cell, id) => _tipKey(cell, id) != null,
        open: _openTip,
        child: PrimaryTextSelection(
          child: GrainBox(
            tile: sceneGrain,
            child: child == null
                ? null
                : WorkspaceShell(
                    router: _router,
                    background: widget.background,
                    replaceSearch: () => _pipeEditorExit.isOpen,
                    child: child,
                  ),
          ),
        ),
      ),
    );
  }
}
