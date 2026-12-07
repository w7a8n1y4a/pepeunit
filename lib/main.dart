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
import 'features/dashboards/dashboard_page.dart';
import 'features/dashboards/dashboards_chrome.dart';
import 'features/dashboards/dashboards_menu_page.dart';
import 'features/dashboards/dashboards_page.dart';
import 'features/dashboards/panel_pages.dart';
import 'features/home/home_page.dart';
import 'features/library/about_page.dart';
import 'features/library/docs_page.dart';
import 'features/library/library_menu_page.dart';
import 'features/library/presentation_page.dart';
import 'features/library/tip_modal.dart';
import 'features/library/support_page.dart';
import 'features/library/tools_page.dart';
import 'features/library/tree_page.dart';
import 'features/menu/placeholder_page.dart';
import 'features/network/instance_page.dart';
import 'features/network/instance_resources_page.dart';
import 'features/network/instance_settings_page.dart';
import 'features/network/member_page.dart';
import 'features/network/setting_category_page.dart';
import 'features/network/network_add_page.dart';
import 'features/network/network_chrome.dart';
import 'features/network/network_lists_page.dart';
import 'features/network/network_page.dart';
import 'features/network/network_search_page.dart';
import 'features/network/users_page.dart';
import 'features/registry/branches_page.dart';
import 'features/registry/credentials_page.dart';
import 'features/registry/registry_create_page.dart';
import 'features/registry/registry_creds_page.dart';
import 'features/registry/registry_menu_page.dart';
import 'features/registry/registry_page.dart';
import 'features/registry/repo_page.dart';
import 'features/units/repository_tags_page.dart';
import 'features/units/name_pick_page.dart';
import 'features/units/unit_access_page.dart';
import 'features/units/unit_control_page.dart';
import 'features/units/unit_create_page.dart';
import 'features/units/unit_forms.dart';
import 'features/units/unit_info_page.dart';
import 'features/units/unit_io_pages.dart';
import 'features/units/unit_pipe_pages.dart';
import 'features/units/unit_page.dart';
import 'features/units/unit_work_pages.dart';
import 'features/units/units_menu_page.dart';
import 'features/units/units_page.dart';
import 'dashboards/dashboard.dart';
import 'hive/background.dart';
import 'hive/grain.dart';
import 'hive/hex_order.dart';
import 'hive/hint.dart';
import 'hive/hex_scene.dart';
import 'hive/page_transition.dart';
import 'hive/scroll_behavior.dart';
import 'library/library.dart';
import 'locale/languages.dart';
import 'registry/registry_view.dart';
import 'registry/repo.dart';

Future<void> main() async {
  // push and replace are how every screen opens. Without this the web
  // address stays on the page that was loaded first.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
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

  @override
  void initState() {
    super.initState();
    if (!widget.desktop) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = AppScope.of(context);
      _desktop = DesktopControls(model, () {
        if (!mounted) return;
        while (model.pickOpen) {
          model.finishPick(null);
        }
        _router.go(unitControlPath());
      })..start();
    });
  }

  late final GoRouter _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomePage()),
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
        path: '/peers',
        builder: (context, state) => const NetworkPage(),
        routes: [
          GoRoute(
            path: 'search',
            builder: (context, state) => NetworkSearchPage(
              scope: scaleTickOf(state.uri, fallback: searchScaleTick),
            ),
            routes: [
              GoRoute(
                path: 'settings',
                builder: (context, state) => const NetworkSearchSettingsPage(),
              ),
            ],
          ),
          GoRoute(
            path: 'allow',
            builder: (context, state) =>
                NetworkListPage(deny: false, scope: scaleTickOf(state.uri)),
          ),
          GoRoute(
            path: 'deny',
            builder: (context, state) =>
                NetworkListPage(deny: true, scope: scaleTickOf(state.uri)),
          ),
          GoRoute(
            path: 'add',
            builder: (context, state) => const NetworkAddPage(),
          ),
          GoRoute(
            path: 'track',
            builder: (context, state) => const NetworkAddPage(track: true),
          ),
          GoRoute(
            path: 'instance',
            builder: (context, state) =>
                InstancePage(url: state.uri.queryParameters['url'] ?? ''),
          ),
          GoRoute(
            path: 'users',
            builder: (context, state) => UsersPage(
              scope: scaleTickOf(state.uri, fallback: searchScaleTick),
            ),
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
                builder: (context, state) => const InstanceResourcesPage(),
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
        builder: (context, state) => const RegistryMenuPage(),
        routes: [
          GoRoute(
            path: 'search',
            builder: (context, state) => RegistryPage(
              scope: scaleTickOf(state.uri, fallback: searchScaleTick),
            ),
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
                builder: (context, state) =>
                    CredentialsPage(uuid: state.pathParameters['uuid']!),
              ),
              GoRoute(
                path: 'versions',
                builder: (context, state) {
                  final uuid = state.pathParameters['uuid']!;
                  final branch = state.uri.queryParameters['branch'];
                  return RepositoryTagsPage(
                    repoUuid: uuid,
                    branch: branch,
                    pick: false,
                    path: Uri(
                      path: '/registry/repo/$uuid/versions',
                      queryParameters: {'branch': ?branch},
                    ).toString(),
                    scope: scaleTickOf(state.uri, fallback: searchScaleTick),
                  );
                },
              ),
              GoRoute(
                path: 'branches',
                builder: (context, state) => BranchesPage(
                  uuid: state.pathParameters['uuid']!,
                  scope: scaleTickOf(state.uri),
                  repo: state.extra is RegistryRepo
                      ? state.extra as RegistryRepo
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/alerts',
        builder: (context, state) => AlertsPage(
          scope: scaleTickOf(state.uri, fallback: searchScaleTick),
        ),
        routes: [
          GoRoute(
            path: 'types',
            builder: (context, state) => const AlertTypesPage(),
          ),
        ],
      ),
      GoRoute(
        path: '/units',
        builder: (context, state) => const UnitsMenuPage(),
        routes: [
          GoRoute(
            path: 'control',
            builder: (context, state) {
              final unit = state.uri.queryParameters['unit'];
              final input = state.uri.queryParameters['input'];
              return UnitControlPage(
                key: ValueKey((unit, input)),
                tick: scaleTickOf(
                  state.uri,
                  fallback: unit != null && input == null
                      ? searchScaleTick
                      : scaleTickMin,
                ),
                unit: unit,
                input: input,
              );
            },
          ),
          GoRoute(
            path: 'search',
            builder: (context, state) => UnitsPage(
              scope: scaleTickOf(state.uri, fallback: searchScaleTick),
            ),
          ),
          GoRoute(
            path: 'pick',
            builder: (context, state) => UnitsPage(
              scope: scaleTickOf(state.uri, fallback: searchScaleTick),
              pick: true,
              outputsOnly: state.uri.queryParameters['outputs'] == '1',
              anyNode: state.uri.queryParameters['nodes'] == '1',
              inputsOnly: state.uri.queryParameters['inputs'] == '1',
            ),
          ),
          GoRoute(
            path: 'pick-user',
            builder: (context, state) => UsersPage(
              scope: scaleTickOf(state.uri, fallback: searchScaleTick),
              pick: true,
            ),
          ),
          GoRoute(
            path: 'outputs',
            builder: (context, state) => UnitIoListPage(
              uuid: state.uri.queryParameters['unit'] ?? '',
              scope: scaleTickOf(state.uri),
              pickOutput: true,
              anyNode: state.uri.queryParameters['nodes'] == '1',
            ),
          ),
          GoRoute(
            path: 'access/kind',
            builder: (context, state) => const AccessKindPage(),
          ),
          GoRoute(
            path: 'pipe/:uuid/data',
            builder: (context, state) => UnitPipeDataPage(
              uuid: state.pathParameters['uuid']!,
              scope: scaleTickOf(state.uri),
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
                builder: (context, state) => RegistryPage(
                  scope: scaleTickOf(state.uri, fallback: searchScaleTick),
                  forUnit: true,
                ),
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
                    scope: scaleTickOf(state.uri),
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
                    scope: scaleTickOf(state.uri, fallback: searchScaleTick),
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
                    auto: query['auto'] == '1',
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
                    title: localized(language, 'Файл релиза', 'Release asset'),
                    icon: 'assets/icons/objects/file.svg',
                    paged: true,
                    scope: scaleTickOf(state.uri),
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
            builder: (context, state) =>
                UnitPage(uuid: state.pathParameters['uuid']!),
            routes: [
              GoRoute(
                path: 'settings',
                builder: (context, state) =>
                    UnitSettingsPage(uuid: state.pathParameters['uuid']!),
              ),
              GoRoute(
                path: 'info',
                builder: (context, state) =>
                    UnitInfoPage(uuid: state.pathParameters['uuid']!),
              ),
              GoRoute(
                path: 'work',
                builder: (context, state) =>
                    UnitWorkPage(uuid: state.pathParameters['uuid']!),
                routes: [
                  GoRoute(
                    path: 'files',
                    builder: (context, state) =>
                        UnitFilesPage(uuid: state.pathParameters['uuid']!),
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
                builder: (context, state) => AccessPage(
                  resourceUuid: state.pathParameters['uuid']!,
                  resourceType: 'Unit',
                  scope: scaleTickOf(state.uri),
                  path: '/units/${state.pathParameters['uuid']}/access',
                ),
              ),
              GoRoute(
                path: 'io',
                builder: (context, state) => UnitIoListPage(
                  uuid: state.pathParameters['uuid']!,
                  scope: scaleTickOf(state.uri),
                ),
                routes: [
                  GoRoute(
                    path: ':io',
                    builder: (context, state) => UnitIoPage(
                      unitUuid: state.pathParameters['uuid']!,
                      uuid: state.pathParameters['io']!,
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
                        builder: (context, state) => UnitLinksPage(
                          unitUuid: state.pathParameters['uuid']!,
                          uuid: state.pathParameters['io']!,
                        ),
                      ),
                      GoRoute(
                        path: 'pipe',
                        builder: (context, state) =>
                            UnitPipePage(uuid: state.pathParameters['io']!),
                      ),
                      GoRoute(
                        path: 'access',
                        builder: (context, state) => AccessPage(
                          resourceUuid: state.pathParameters['io']!,
                          resourceType: 'UnitIO',
                          scope: scaleTickOf(state.uri),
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
        builder: (context, state) => const DashboardsMenuPage(),
        routes: [
          GoRoute(
            path: 'search',
            builder: (context, state) => DashboardsPage(
              scope: scaleTickOf(state.uri, fallback: searchScaleTick),
            ),
          ),
          GoRoute(
            path: 'new',
            builder: (context, state) => const DashboardCreatePage(),
          ),
          GoRoute(
            path: 'type',
            builder: (context, state) => NamePickPage(
              title: localized(
                AppScope.of(context).vault.language,
                'Тип',
                'Type',
              ),
              icon: 'assets/icons/objects/brick.svg',
              color: dashboardsColor,
              scope: scaleTickOf(state.uri),
              path: '/dashboards/type',
              paged: true,
              load: () async => [
                for (final type in panelTypes)
                  (id: type.value, label: type.label),
              ],
            ),
          ),
          GoRoute(
            path: ':uuid',
            builder: (context, state) =>
                DashboardPage(uuid: state.pathParameters['uuid']!),
            routes: [
              GoRoute(
                path: 'delete',
                builder: (context, state) =>
                    DashboardDeletePage(uuid: state.pathParameters['uuid']!),
              ),
              GoRoute(
                path: 'panels',
                builder: (context, state) => PanelsPage(
                  uuid: state.pathParameters['uuid']!,
                  scope: scaleTickOf(state.uri),
                ),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (context, state) =>
                        PanelCreatePage(uuid: state.pathParameters['uuid']!),
                  ),
                  GoRoute(
                    path: ':pid',
                    builder: (context, state) => PanelPage(
                      dashboardUuid: state.pathParameters['uuid']!,
                      uuid: state.pathParameters['pid']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'nodes',
                        builder: (context, state) => PanelNodesPage(
                          dashboardUuid: state.pathParameters['uuid']!,
                          uuid: state.pathParameters['pid']!,
                          scope: scaleTickOf(state.uri),
                        ),
                        routes: [
                          GoRoute(
                            path: 'new',
                            builder: (context, state) => PanelNodeFormPage(
                              panelUuid: state.pathParameters['pid']!,
                              ioUuid: state.uri.queryParameters['io'] ?? '',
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
        ],
      ),
      GoRoute(
        path: '/library',
        builder: (context, state) => const LibraryMenuPage(),
        routes: [
          GoRoute(
            path: 'presentation',
            builder: (context, state) => PresentationPage(
              language: AppScope.of(context).vault.language,
              onClose: () => closeLibrary(context, '/library'),
              onDocs: () => context.go('/library/docs?doc=user/start'),
              onHome: () => context.go('/'),
            ),
          ),
          GoRoute(
            path: 'about',
            builder: (context, state) => const AboutPage(),
            routes: [
              GoRoute(
                path: 'apps',
                builder: (context, state) => const NativeAppsPage(),
              ),
              GoRoute(
                path: 'social',
                builder: (context, state) => const SocialLinksPage(),
              ),
              GoRoute(
                path: 'support',
                builder: (context, state) => const SupportPage(),
              ),
            ],
          ),
          GoRoute(
            path: 'tools',
            builder: (context, state) => const ToolsPage(),
          ),
          GoRoute(
            path: 'tree',
            builder: (context, state) =>
                TreePage(node: state.uri.queryParameters['node'] ?? '/'),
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
      return _router.routerDelegate.currentConfiguration.fullPath;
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
    await showGeneralDialog<void>(
      context: context,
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Pepeunit',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const UniformScrollBehavior(),
      theme: ThemeData(
        brightness: Brightness.dark,
        fontFamily: 'OpenGost Type B',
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
          primary: Color(0xFFFF9800),
          surface: sceneBackground,
          onSurface: Color(0xFFFFFFFF),
        ),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: Color(0xFFFFFFFF), fontSize: 16),
          titleMedium: TextStyle(color: Color(0xFFFFFFFF), fontSize: 18),
          headlineSmall: TextStyle(color: Color(0xFFFFFFFF), fontSize: 28),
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
      // One mosaic under the router, so it stays put while screens change.
      builder: (context, child) => HintHost(
        has: (cell, id) => _tipKey(cell, id) != null,
        open: _openTip,
        child: GrainBox(
          tile: sceneGrain,
          child: Stack(
            fit: StackFit.expand,
            children: [if (widget.background) const HiveBackground(), ?child],
          ),
        ),
      ),
    );
  }
}
