import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../account/avatar_image.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../billing/settings.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../instances/network_view.dart';
import '../../instances/overview_resources.dart';
import '../../instances/portrait.dart';
import '../../instances/settings_catalog.dart';
import '../../locale/fonts.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/back.dart';
import '../billing/owner_actions.dart';
import '../workspace/app_shell.dart';
import '../workspace/avatar_editor.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/instance_statistics_strip.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'calibration_command.dart';
import 'instance_dashboard.dart';
import 'instance_operations.dart';
import 'instance_overview_charts.dart';
import 'instance_peers_page.dart';
import 'instance_sections.dart';
import 'instance_settings_content.dart';
import 'network_chrome.dart';
import 'users_page.dart';

class InstancePage extends StatefulWidget {
  const InstancePage({
    required this.url,
    this.initialSection = 'overview',
    super.key,
  });

  final String url;
  final String initialSection;

  @override
  State<InstancePage> createState() => _InstancePageState();
}

class _InstancePageState extends State<InstancePage> {
  late String _section = widget.initialSection;
  final _contentScroll = ScrollController(keepScrollOffset: false);
  final _sideScroll = ScrollController(keepScrollOffset: false);
  final _dashboardRegion = GlobalKey();
  WorkspaceScrollTargets? _scrollTargets;
  String? _portraitFailure;
  int _portraitRevision = 0;
  String? _pending;
  String? _failure;
  String? _message;
  var _confirmDelete = false;
  Future<InstanceOverviewResources>? _overviewResources;
  (String?, String?, bool, bool)? _overviewSession;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    if (model.federationDisabled &&
        (_section == InstanceSection.moderation.id ||
            _section == InstanceSection.peerModeration.id)) {
      _section = InstanceSection.overview.id;
    }
    final session = (
      model.target?.url,
      model.target?.userUuid,
      model.signedIn,
      model.federationApiAvailable,
    );
    if (_overviewSession == null || _overviewSession?.$1 != session.$1) {
      _loadPortrait(model);
    }
    if (_overviewSession != session) {
      _overviewSession = session;
      _overviewResources = null;
    }
    final targets = WorkspaceScrollTargets.maybeOf(context);
    if (!identical(targets, _scrollTargets)) {
      _scrollTargets?.unregister(_contentScroll);
      _scrollTargets = targets;
    }
    targets?.register(_contentScroll, ModalRoute.of(context));
  }

  @override
  void didUpdateWidget(InstancePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection ||
        oldWidget.url != widget.url) {
      _section = widget.initialSection;
      _resetScroll();
    }
    if (oldWidget.url != widget.url) {
      if (_sideScroll.hasClients) _sideScroll.jumpTo(0);
      _pending = null;
      _failure = null;
      _message = null;
      _confirmDelete = false;
      _overviewResources = null;
      _loadPortrait(AppScope.of(context));
    }
  }

  @override
  void dispose() {
    _scrollTargets?.unregister(_contentScroll);
    _contentScroll.dispose();
    _sideScroll.dispose();
    super.dispose();
  }

  void _resetScroll() {
    if (_contentScroll.hasClients) _contentScroll.jumpTo(0);
  }

  void _loadPortrait(AppModel model, {bool refresh = false}) {
    final revision = ++_portraitRevision;
    _portraitFailure = null;
    final url = widget.url;
    if (url.isEmpty || url == model.target?.url) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || revision != _portraitRevision) return;
      try {
        await model.loadInstancePortrait(url, refresh: refresh);
      } catch (error) {
        if (mounted && revision == _portraitRevision) {
          setState(() => _portraitFailure = '$error');
        }
      }
    });
  }

  void _select(String id) {
    if (_section == id) return;
    setState(() {
      _section = id;
      _confirmDelete = false;
    });
    _resetScroll();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final target = model.target;
    final url = widget.url;
    final current = url.isNotEmpty && target?.url == url;
    final signedIn = current && target?.signedIn == true;
    final owner = signedIn && target?.ownsInstance == true;
    final billingSupported =
        signedIn &&
        (model.billingSupported ||
            (owner && model.targetSettings?.containsKey(billingFlag) == true));
    final staff = target?.signedIn == true && target?.managesPeers == true;
    final peer = model.federationDisabled ? null : model.peers[url];
    final canModeratePeer =
        !model.federationApiAvailable &&
        widget.initialSection == InstanceSection.peerModeration.id &&
        staff &&
        peer != null;
    final portrait = model.portraitOf(url);
    final profileFailure = current
        ? model.targetProfileFailure
        : portrait == null
        ? _portraitFailure
        : null;
    final loadingProfile = current
        ? model.targetProfilePending
        : model.vault.recordFor(url)?.signedIn == true &&
              portrait == null &&
              profileFailure == null;
    final showTelegram =
        signedIn && model.vault.hasKey && portrait?.telegram == true;
    final federation = !model.federationDisabled;
    final (
      :menu,
      :active,
      :settingsCategory,
      :resourceHistory,
    ) = selectInstanceSection(
      _section,
      signedIn: signedIn,
      owner: owner,
      staff: current && staff,
      canModeratePeer: canModeratePeer,
      federationDisabled: model.federationDisabled,
      billingSupported: billingSupported,
      dataPipeEnabled: model.dataPipeEnabled,
    );
    final session = (target?.url, target?.userUuid);
    final dashboard =
        active == InstanceSection.dashboard && settingsCategory == null;
    Widget monitoring({
      Widget? scrollHeader,
      EdgeInsetsGeometry scrollPadding = EdgeInsets.zero,
    }) => KeyedSubtree(
      key: _dashboardRegion,
      child: InstanceDashboardContent(
        key: ValueKey((session, resourceHistory, target?.role)),
        owner: owner,
        scrollController: _contentScroll,
        scrollHeader: scrollHeader,
        scrollPadding: scrollPadding,
        showLimits: resourceHistory,
        onLimits: () => _select('resource-limits'),
      ),
    );
    final content = switch (active) {
      InstanceSection.users => UsersPage(
        key: ValueKey(session),
        scope: scaleTickMax,
        embedded: true,
        onDirectoryNavigation: _resetScroll,
      ),
      InstanceSection.dashboard when dashboard => monitoring(),
      InstanceSection.commands => InstanceOperations(key: ValueKey(session)),
      InstanceSection.calibration => CalibrationCommand(
        key: ValueKey((session, target?.role)),
      ),
      InstanceSection.announcements => OwnerAnnouncements(
        key: ValueKey(session),
      ),
      InstanceSection.moderation => InstancePeersPage(key: ValueKey(session)),
      InstanceSection.peerModeration => _moderation(
        language,
        peer!,
        federation,
      ),
      InstanceSection.overview => _overview(model, language, portrait, peer),
      InstanceSection.dashboard || InstanceSection.settings => _settingsPanel(
        language,
        settingsCategory!,
        session,
        billingSupported: billingSupported,
      ),
    };
    final image = url.isEmpty
        ? null
        : _portrait(
            model,
            language,
            portrait,
            peer,
            current: current,
            role: signedIn ? target?.role : null,
            owner: owner,
          );
    final feedback = [
      if (loadingProfile)
        const LinearProgressIndicator(
          key: ValueKey('instance-profile-loading'),
          minHeight: 2,
        )
      else if (profileFailure != null)
        CatalogError(
          key: const ValueKey('instance-profile-error'),
          language: language,
          error: profileFailure,
          retry: current
              ? model.refreshTarget
              : () => setState(() => _loadPortrait(model, refresh: true)),
          action: CatalogButton(
            label: localized(language, 'Выбрать инстанс', 'Choose instance'),
            icon: Icons.swap_horiz,
            hint: 'shell-instance',
            onPressed: () => context.go('/peers/search'),
          ),
        ),
      ..._feedback(language),
    ];

    Widget pageContent({Widget? portrait}) {
      if (dashboard) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...feedback,
            Expanded(child: content),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [...feedback, ?portrait, content],
      );
    }

    return LayoutBuilder(
      builder: (context, viewport) {
        final short = viewport.maxHeight < 300;
        final compact = viewport.maxWidth < detailSideMinWidth;
        final page = WorkspacePage(
          title: url.isEmpty
              ? localized(language, 'Инстанс', 'Instance')
              : instanceHost(url),
          primaryAction: url.isEmpty
              ? null
              : !showTelegram
              ? _favorite(model, language, current)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Flexible(child: _telegramButton(model, language)),
                    Flexible(child: _favorite(model, language, current)),
                  ],
                ),
          compactActions: [
            if (showTelegram) _telegramButton(model, language, iconOnly: true),
            if (url.isNotEmpty)
              _favorite(model, language, current, iconOnly: true),
          ],
          onBack: short ? null : () => popOrHome(context),
          scrollable: false,
          contentBuilder: compact
              ? (context, header, padding, _) {
                  final controls = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      _compactNavigation(language, menu, active),
                      const SizedBox(height: 12),
                      if (dashboard) ...feedback,
                    ],
                  );
                  if (dashboard) {
                    return monitoring(
                      scrollHeader: controls,
                      scrollPadding: padding,
                    );
                  }
                  return SingleChildScrollView(
                    controller: _contentScroll,
                    primary: false,
                    padding: padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        controls,
                        pageContent(
                          portrait: active == InstanceSection.overview
                              ? image
                              : null,
                        ),
                      ],
                    ),
                  );
                }
              : null,
          child: compact
              ? const SizedBox.shrink()
              : DetailViewport(
                  controller: _contentScroll,
                  scrollContent: !dashboard,
                  scrollSidebar: false,
                  compactNavigation: _compactNavigation(language, menu, active),
                  side: WorkspaceWheelRegion(
                    onWheel: (event) {
                      if (!dashboard) forwardWorkspaceWheel(_sideScroll, event);
                      forwardWorkspaceWheel(_contentScroll, event);
                    },
                    child: Scrollbar(
                      controller: _sideScroll,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _sideScroll,
                        primary: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            ?image,
                            _sideNavigation(language, menu, active),
                          ],
                        ),
                      ),
                    ),
                  ),
                  content: (context, bounds, compact) => pageContent(
                    portrait:
                        compact &&
                            bounds.maxHeight >= 70 &&
                            active == InstanceSection.overview
                        ? image
                        : null,
                  ),
                ),
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerSignal: (event) =>
              forwardWorkspaceWheel(_contentScroll, event),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: compact
                ? page
                : _InstanceScrollbar(controller: _contentScroll, child: page),
          ),
        );
      },
    );
  }

  Widget _favorite(
    AppModel model,
    String language,
    bool current, {
    bool iconOnly = false,
  }) {
    final operation = current ? 'clear' : 'target';
    return CatalogButton(
      key: const ValueKey('instance-favorite'),
      label: current
          ? localized(language, 'Убрать из избранного', 'Remove from favorites')
          : localized(language, 'Сделать избранным', 'Make favorite'),
      hint: operation,
      icon: current ? Icons.star_rounded : Icons.star_border_rounded,
      iconOnly: iconOnly,
      primary: true,
      danger: current,
      busy: _pending == 'clear',
      onPressed: _pending == null
          ? current
                ? () => _run('clear', model.clearTarget)
                : () => _selectFavorite(model)
          : null,
    );
  }

  // Selecting a favorite changes the model immediately. Its network refresh
  // can outlive the page and must leave the star usable.
  Future<void> _selectFavorite(AppModel model) async {
    final url = widget.url;
    setState(() {
      _failure = null;
      _message = null;
    });
    try {
      await model.selectTarget(url);
    } catch (error) {
      if (mounted && widget.url == url && model.target?.url == url) {
        setState(() => _failure = '$error');
      }
    }
  }

  Widget _telegramButton(
    AppModel model,
    String language, {
    bool iconOnly = false,
  }) => CatalogButton(
    key: const ValueKey('instance-telegram'),
    label: localized(language, 'Телеграм бот', 'Telegram Bot'),
    hint: 'telegram',
    leading: SvgPicture.asset(
      'assets/icons/services/telegram.svg',
      width: 20,
      height: 20,
      colorFilter: ColorFilter.mode(
        _pending == null ? sceneBackground : hexMuted,
        BlendMode.srcIn,
      ),
    ),
    iconOnly: iconOnly,
    primary: true,
    busy: _pending == 'telegram',
    onPressed: _pending == null ? () => _telegram(model) : null,
  );

  Widget _siteActions(Uri site, AppModel model, String language) => Row(
    spacing: 8,
    children: [
      Expanded(
        child: CatalogButton(
          key: const ValueKey('instance-site'),
          label: localized(language, 'Открыть инстанс', 'Open instance'),
          hint: 'instance-site',
          icon: Icons.open_in_new,
          fullWidth: true,
          busy: _pending == 'open-site',
          onPressed: _pending == null
              ? () => _run('open-site', () => model.openExternal(site))
              : null,
        ),
      ),
      CatalogButton(
        key: const ValueKey('instance-copy-address'),
        label: localized(language, 'Скопировать адрес', 'Copy address'),
        hint: 'button-copy',
        icon: Icons.copy_outlined,
        iconOnly: true,
        busy: _pending == 'copy-address',
        onPressed: _pending == null
            ? () => _run(
                'copy-address',
                () => Clipboard.setData(ClipboardData(text: site.toString())),
                message: localized(
                  language,
                  'Адрес скопирован',
                  'Address copied',
                ),
              )
            : null,
      ),
    ],
  );

  Widget _portrait(
    AppModel model,
    String language,
    InstancePortrait? portrait,
    PeerHead? peer, {
    required bool current,
    required String? role,
    required bool owner,
  }) {
    final version = portrait?.version;
    final site = instanceSite(widget.url);
    final tag = current
        ? localized(language, 'Избранный инстанс', 'Favorite instance')
        : peer == null
        ? null
        : trustLabel(language, peer.trust);
    return DetailPortrait(
      key: const ValueKey('instance-portrait'),
      portrait: _avatar(model, language, owner),
      footer: site == null ? null : _siteActions(site, model, language),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          if (owner)
            Text(
              avatarFormats(language),
              style: const TextStyle(color: workspaceSecondary),
            ),
          if (tag != null)
            WorkspaceStatusText(
              label: tag,
              tone: current
                  ? WorkspaceStatusTone.success
                  : trustStatusTone(peer!.trust),
            ),
          if (role != null || version != null)
            Text.rich(
              TextSpan(
                children: [
                  if (role != null)
                    TextSpan(
                      text: roleLabel(language, role),
                      style: TextStyle(color: memberRoleTone(role).color),
                    ),
                  if (version != null)
                    TextSpan(text: role == null ? 'v$version' : ' · v$version'),
                ],
              ),
              style: const TextStyle(color: workspaceSecondary),
            ),
        ],
      ),
    );
  }

  Widget _settingsPanel(
    String language,
    String active,
    (String?, String?) session, {
    required bool billingSupported,
  }) {
    final settings = AppScope.of(context).targetSettings;
    final roots = [
      if (billingSupported) 'resource-limits',
      ...ownerSettingSections,
    ];
    final groupId = _rootCategory(active, roots);
    final selected = settingCategory(active);
    if (settings != null &&
        selected != null &&
        !settingSectionOpen(selected, settings) &&
        groupId != null) {
      active = groupId;
    }
    final content = InstanceSettingsContent(
      key: ValueKey(session),
      categoryId: active,
      onCalibration: () => _select(InstanceSection.calibration.id),
    );
    if (groupId == null) return content;
    final group = settingCategory(groupId)!;
    final subcategories = [
      for (final id in group.links)
        if (settingCategory(id) case final category?)
          if (id == active ||
              (settings != null && settingSectionOpen(category, settings)))
            category,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        WorkspaceSurface(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in roots)
                    if (settingCategory(id) case final category?)
                      _categoryButton(
                        category,
                        language,
                        selected: id == groupId,
                      ),
                ],
              ),
              if (subcategories.isNotEmpty) ...[
                const Divider(height: 1, color: workspaceBorder),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in subcategories)
                      _categoryButton(
                        category,
                        language,
                        selected: category.id == active,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        content,
      ],
    );
  }

  Widget _categoryButton(
    SettingCategory category,
    String language, {
    required bool selected,
  }) => CatalogButton(
    key: ValueKey('instance-setting-${category.id}'),
    label: category.id == 'resource-limits'
        ? localized(language, 'Лимиты и монетизация', 'Limits and billing')
        : phrase(language, category.titles),
    hint: category.id == 'resource-limits' ? 'limits' : 'instance-sections',
    selected: selected,
    onPressed: () => _select(category.id),
  );

  Widget _compactNavigation(
    String language,
    List<InstanceSection> options,
    InstanceSection active,
  ) {
    final label = localized(language, 'Раздел инстанса', 'Instance section');
    return HintTarget(
      id: 'instance-sections',
      title: label,
      color: networkColor,
      child: WorkspaceSelect<String>(
        key: const ValueKey('instance-sections'),
        label: label,
        value: active.id,
        options: [
          for (final option in options)
            WorkspaceSelectOption(option.id, option.label(language)),
        ],
        onChanged: _select,
      ),
    );
  }

  Widget _sideNavigation(
    String language,
    List<InstanceSection> options,
    InstanceSection active,
  ) => WorkspaceSurface(
    padding: const EdgeInsets.all(6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: [
        for (final option in options)
          HintTarget(
            id: option.hint,
            title: option.label(language),
            color: networkColor,
            child: Semantics(
              selected: active == option,
              child: TextButton(
                key: ValueKey('instance-section-${option.id}'),
                onPressed: () => _select(option.id),
                style: TextButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  foregroundColor: active == option
                      ? networkColor
                      : workspaceSecondary,
                  backgroundColor: active == option
                      ? networkColor.withValues(alpha: .13)
                      : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  shape: const BeveledRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(5)),
                  ),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    SvgPicture.asset(
                      option.icon,
                      width: 22,
                      height: 22,
                      colorFilter: ColorFilter.mode(
                        active == option ? networkColor : hexMuted,
                        BlendMode.srcIn,
                      ),
                    ),
                    Expanded(child: Text(option.label(language))),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _overview(
    AppModel model,
    String language,
    InstancePortrait? portrait,
    PeerHead? peer,
  ) {
    final url = widget.url;
    if (url.isEmpty) {
      return WorkspaceSurface(
        padding: const EdgeInsets.all(18),
        child: Text(
          localized(language, 'Инстанс не выбран', 'No instance selected'),
        ),
      );
    }
    if (portrait == null &&
        model.target?.url != url &&
        model.vault.recordFor(url)?.signedIn != true) {
      return WorkspaceSurface(
        padding: const EdgeInsets.all(18),
        child: Text(
          localized(
            language,
            'Сделайте инстанс избранным, чтобы войти и загрузить его данные. Первый вход возможен, если открыта регистрация.',
            'Make this instance your favorite to sign in and load its details. First-time sign-in requires open registration.',
          ),
        ),
      );
    }
    final flags = portrait == null
        ? null
        : _instanceFeatures(language, portrait);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        InstanceStatisticsStrip(
          id: 'instance-overview',
          language: language,
          repositories: portrait?.repos,
          devices: portrait?.units,
          connectionsPercent: portrait?.connectionsPercent,
          users: portrait?.users,
        ),
        if (portrait?.registration == false &&
            model.vault.recordFor(url)?.signedIn != true)
          Text(
            localized(
              language,
              'На этом инстансе регистрация закрыта. Войти можно с ключом существующего аккаунта.',
              'Registration is closed on this instance. You can sign in with an existing account key.',
            ),
          ),
        if (model.federationSummary case final summary?
            when url == model.target?.url && !model.federationDisabled)
          DetailSection(
            title: localized(language, 'Федерация', 'Federation'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(summary.local ? 'Local' : 'Global'),
                SelectableText(summary.keyHash),
                CatalogButton(
                  label: localized(language, 'Поиск аппаратов', 'Find units'),
                  icon: Icons.search,
                  hint: 'peer-units',
                  onPressed: () => context.push('/units/search'),
                ),
              ],
            ),
          ),
        if (flags != null)
          WorkspaceSurface(
            key: const ValueKey('instance-overview-flags-card'),
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: flags,
            ),
          ),
        _overviewChecks(
          language,
          portrait,
          peer,
          showPolling: !model.federationDisabled,
        ),
        if (portrait != null &&
            (portrait.email.isNotEmpty || portrait.telegramContact.isNotEmpty))
          DetailSection(
            title: localized(
              language,
              'Контактная информация',
              'Contact information',
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (portrait.email.isNotEmpty) SelectableText(portrait.email),
                if (portrait.telegramContact.isNotEmpty)
                  SelectableText(portrait.telegramContact),
              ],
            ),
          ),
        if (model.canReadInstanceOverview(url))
          FutureBuilder(
            future: _overviewResources ??= model.publicInstanceResources(url),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const WorkspaceSurface(
                  padding: EdgeInsets.all(16),
                  child: LinearProgressIndicator(),
                );
              }
              if (snapshot.hasError) {
                return CatalogError(
                  language: language,
                  error: '${snapshot.error}',
                  retry: () => setState(() => _overviewResources = null),
                );
              }
              return InstanceOverviewCharts(
                language: language,
                resources: snapshot.requireData,
              );
            },
          ),
      ],
    );
  }

  Widget _overviewChecks(
    String language,
    InstancePortrait? portrait,
    PeerHead? peer, {
    required bool showPolling,
  }) {
    final testStatus = portrait?.testsStatus;
    final testPercent = portrait?.testsPercent;
    final ping = peer?.lastPing;
    final pollingStatus = peer?.collectionStatus;
    String t(String ru, String en) => localized(language, ru, en);
    final cards = [
      _overviewCheck(
        'tests',
        t('Интеграционные тесты', 'Integration tests'),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (testPercent != null) _checkValue('${testPercent.round()}%'),
            if (testStatus != null)
              WorkspaceStatusText(
                label: integrationTestStatusLabel(language, testStatus),
                tone: WorkspaceStatusTone.fromResult(testStatus),
                compact: true,
              ),
            if (testPercent == null && testStatus == null) _checkValue('—'),
          ],
        ),
      ),
      if (showPolling) ...[
        _overviewCheck(
          'ping',
          t('Пинг', 'Ping'),
          _checkValue(ping == null ? '—' : '${ping.round()} ${t('мс', 'ms')}'),
        ),
        _overviewCheck(
          'poll-successes',
          t('Успешные опросы подряд', 'Consecutive successful polls'),
          _checkValue(peer?.consecutiveSuccessCount.toString() ?? '—'),
        ),
        _overviewCheck(
          'poll-status',
          t('Статус опроса', 'Polling status'),
          pollingStatus == null
              ? _checkValue('—')
              : WorkspaceStatusText(
                  label: switch (pollingStatus) {
                    'Success' => t('Успешно', 'Succeeded'),
                    'Timeout' => t('Время ожидания истекло', 'Timed out'),
                    'Blocking' => trustLabel(language, pollingStatus),
                    'Error' => t('Ошибка', 'Error'),
                    _ => pollingStatus,
                  },
                  tone: switch (pollingStatus) {
                    'Timeout' => WorkspaceStatusTone.warning,
                    'Blocking' => WorkspaceStatusTone.error,
                    _ => WorkspaceStatusTone.fromResult(pollingStatus),
                  },
                ),
        ),
      ],
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 14.0;
        final scaler = layoutTextScalerOf(context);
        final width = constraints.maxWidth;
        final columns = width >= scaler.scale(680)
            ? 4
            : width >= scaler.scale(320)
            ? 2
            : 1;
        if (columns == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: cards,
          );
        }
        return Column(
          spacing: gap,
          children: [
            for (var start = 0; start < cards.length; start += columns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [
                    for (final card in cards.skip(start).take(columns))
                      Expanded(child: card),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _overviewCheck(String id, String title, Widget value) =>
      WorkspaceSurface(
        key: ValueKey('instance-overview-$id'),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: 6,
          children: [
            Text(title, style: const TextStyle(color: workspaceSecondary)),
            value,
          ],
        ),
      );

  Widget _checkValue(String value) =>
      Text(value, style: const TextStyle(fontSize: 22, height: 1.1));

  Widget? _instanceFeatures(String language, InstancePortrait portrait) {
    final features = <(String, bool?)>[
      ('DataPipe', portrait.datapipe),
      (localized(language, 'Федерация', 'Federation'), portrait.federation),
      ('Telegram', portrait.telegram),
      (localized(language, 'Биллинг', 'Billing'), portrait.billing),
      (
        localized(language, 'Регистрация', 'Registration'),
        portrait.registration,
      ),
    ];
    if (!features.any((item) => item.$2 != null)) return null;
    return Column(
      key: const ValueKey('instance-overview-flags'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Semantics(
          header: true,
          child: Text(
            localized(language, 'Флаги', 'Feature flags'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            for (final (label, enabled) in features)
              if (enabled != null)
                Semantics(
                  label:
                      '$label: ${enabled ? localized(language, 'Включено', 'Enabled') : localized(language, 'Выключено', 'Disabled')}',
                  excludeSemantics: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        enabled
                            ? Icons.check_circle_outline
                            : Icons.remove_circle_outline,
                        size: 15,
                        color: enabled ? addColor : hexMuted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        label,
                        style: const TextStyle(color: workspaceSecondary),
                      ),
                    ],
                  ),
                ),
          ],
        ),
        if (portrait.billing == false)
          Text(localized(language, 'Бесплатно', 'Free'))
        else if (portrait.billing == true) ...[
          Text(
            localized(
              language,
              'Ставки последнего часа',
              'Last completed hour',
            ),
          ),
          if (portrait.messagePrice case final value?)
            Text(
              '${localized(language, "3 600 сообщений", "3,600 messages")} · ${value.amount}',
            ),
          if (portrait.storagePrice case final value?)
            Text(
              '${localized(language, "1 ГБ в час", "1 GB / hour")} · ${value.amount}',
            ),
        ],
      ],
    );
  }

  Widget _avatar(AppModel model, String language, bool owner) {
    final enabled = owner && _pending == null;
    return AvatarEditor(
      image: model.iconOf(widget.url),
      icon: 'assets/icons/objects/instance.svg',
      language: language,
      hint: 'instance-avatar',
      editable: owner,
      busy: _pending == 'avatar',
      onPick: enabled
          ? () => _uploadAvatar(
              model,
              language,
              () => pickAvatarFile(
                model.files,
                localized(language, 'Картинка инстанса', 'Instance picture'),
              ),
            )
          : null,
      onDrop: enabled ? (read) => _uploadAvatar(model, language, read) : null,
    );
  }

  List<Widget> _feedback(String language) => [
    if (_failure case final failure?)
      CatalogError(language: language, error: failure),
    if (_message case final message?)
      Semantics(
        liveRegion: true,
        child: WorkspaceStatusText(
          label: message,
          tone: WorkspaceStatusTone.success,
        ),
      ),
  ];

  Widget _moderation(String language, PeerHead peer, bool federation) {
    final model = AppScope.of(context);
    final url = widget.url;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorkspaceSurface(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                localized(language, 'Модерация', 'Moderation'),
                style: const TextStyle(fontSize: 24),
              ),
              const SizedBox(height: 6),
              WorkspaceStatusText(
                label: trustLabel(language, peer.trust),
                tone: trustStatusTone(peer.trust),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in peerActions(
                    trust: peer.trust,
                    federation: federation,
                  ))
                    switch (id) {
                      'trust' => _action(
                        id,
                        localized(language, 'Доверять', 'Trust'),
                        () => _run(id, () => model.setTrust(url, 'Trust')),
                      ),
                      'block' => _action(
                        id,
                        localized(language, 'Блокировать', 'Block'),
                        () => _run(id, () => model.setTrust(url, 'Blocking')),
                      ),
                      'scan' => _action(
                        id,
                        localized(language, 'Опрос', 'Scan'),
                        () => _run(
                          id,
                          () => model.scanPeer(url),
                          message: localized(
                            language,
                            'Опрос завершён',
                            'Poll completed',
                          ),
                        ),
                      ),
                      'delete' => _action(
                        id,
                        localized(language, 'Удалить', 'Delete'),
                        () => setState(() => _confirmDelete = true),
                        danger: true,
                        primary: true,
                      ),
                      _ => const SizedBox.shrink(),
                    },
                ],
              ),
              if (_confirmDelete) ...[
                const SizedBox(height: 14),
                Text(
                  localized(
                    language,
                    'Удалить этот инстанс из соседей?',
                    'Remove this instance from peers?',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    _action(
                      'cancel',
                      localized(language, 'Отмена', 'Cancel'),
                      () => setState(() => _confirmDelete = false),
                    ),
                    _action(
                      'delete',
                      localized(
                        language,
                        'Подтвердить удаление',
                        'Confirm removal',
                      ),
                      () async {
                        final ok = await _run(
                          'delete',
                          () => model.deletePeer(url),
                        );
                        if (ok && mounted) popOrHome(context);
                      },
                      danger: true,
                      primary: true,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _action(
    String id,
    String label,
    VoidCallback? onTap, {
    bool primary = false,
    bool danger = false,
  }) => InstanceAction(
    hint: id,
    label: label,
    onPressed: _pending == null ? onTap : null,
    busy: _pending == id,
    primary: primary,
    danger: danger,
  );

  Future<void> _uploadAvatar(
    AppModel model,
    String language,
    Future<Uint8List?> Function() read,
  ) async {
    final session = model.target;
    final token = session?.token;
    bool current() =>
        mounted &&
        identical(session, model.target) &&
        session?.token == token &&
        session?.url == widget.url &&
        session?.signedIn == true &&
        session?.ownsInstance == true;
    await _run('avatar', () async {
      final png = await editAvatar(context, language, read, current: current);
      if (png == null || !current()) return;
      await model.setInstanceIcon(png);
      if (current()) _showAvatarSaved(language);
    });
  }

  void _showAvatarSaved(String language) {
    setState(
      () => _message = localized(language, 'Аватар сохранён', 'Avatar saved'),
    );
  }

  Future<void> _telegram(AppModel model) async {
    final url = widget.url;
    final user = model.target?.userUuid;
    await _run('telegram', () async {
      final link = await model.verificationLink(url);
      if (!mounted ||
          widget.url != url ||
          model.target?.url != url ||
          model.target?.userUuid != user ||
          !model.signedIn ||
          model.portraitOf(url)?.telegram != true) {
        return;
      }
      await model.openExternal(Uri.parse(link));
    });
  }

  Future<bool> _run(
    String id,
    Future<void> Function() action, {
    String? message,
  }) async {
    if (_pending != null) return false;
    final url = widget.url;
    setState(() {
      _pending = id;
      _failure = null;
      _message = null;
    });
    try {
      await action();
      if (!mounted || widget.url != url) return false;
      if (message != null) setState(() => _message = message);
      return true;
    } catch (error) {
      if (mounted && widget.url == url) setState(() => _failure = '$error');
      return false;
    } finally {
      if (mounted && widget.url == url) setState(() => _pending = null);
    }
  }
}

class _InstanceScrollbar extends StatelessWidget {
  const _InstanceScrollbar({required this.controller, required this.child});

  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, viewport) {
      BuildContext? scrollbarContext;

      bool update(ScrollMetrics metrics, BuildContext? source) {
        final origin = scrollbarContext;
        if (origin != null &&
            source != null &&
            controller.positions.length == 1 &&
            identical(
              Scrollable.maybeOf(source)?.position,
              controller.position,
            )) {
          // The track spans the page, while the scroll position belongs to the
          // content below the fixed headers. Keep the real scroll range.
          ScrollMetricsNotification(
            metrics: metrics.copyWith(viewportDimension: viewport.maxHeight),
            context: origin,
          ).dispatch(origin);
        }
        return false;
      }

      return RawScrollbar(
        key: const ValueKey('instance-content-scrollbar'),
        controller: controller,
        notificationPredicate: (notification) =>
            identical(notification.context, scrollbarContext),
        scrollbarOrientation: ScrollbarOrientation.right,
        padding: EdgeInsets.zero,
        thumbVisibility: true,
        trackVisibility: true,
        thumbColor: workspaceSecondary.withValues(alpha: .7),
        trackColor: workspaceBorder.withValues(alpha: .45),
        interactive: true,
        thickness: 10,
        radius: const Radius.circular(5),
        child: Builder(
          builder: (context) {
            scrollbarContext = context;
            return NotificationListener<ScrollMetricsNotification>(
              onNotification: (event) => update(event.metrics, event.context),
              child: NotificationListener<ScrollNotification>(
                onNotification: (event) {
                  if (event is ScrollUpdateNotification ||
                      event is OverscrollNotification) {
                    return update(event.metrics, event.context);
                  }
                  return false;
                },
                child: child,
              ),
            );
          },
        ),
      );
    },
  );
}

String? _rootCategory(String active, List<String> roots) {
  for (final id in roots) {
    if (id == active || settingCategory(id)?.links.contains(active) == true) {
      return id;
    }
  }
  return null;
}
