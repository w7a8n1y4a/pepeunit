import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../account/alerts.dart';
import '../../account/icon_file.dart';
import '../../app_model.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../instances/network_view.dart';
import '../../instances/portrait.dart';
import '../../instances/settings_catalog.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../locale/roles.dart';
import '../../navigation/back.dart';
import '../workspace/app_shell.dart';
import '../workspace/avatar_editor.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/workspace_page.dart';
import '../workspace/workspace_select.dart';
import 'instance_dashboard.dart';
import 'instance_operations.dart';
import 'instance_peers_page.dart';
import 'instance_settings_content.dart';
import 'network_chrome.dart';
import 'users_page.dart';

typedef _Section = ({String id, String label, String icon});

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
  final _dashboardRegion = GlobalKey();
  WorkspaceScrollTargets? _scrollTargets;
  String? _pending;
  String? _failure;
  String? _message;
  var _confirmDelete = false;
  Timer? _resignClock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _watchResign());
    _loadPortrait();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
      _pending = null;
      _failure = null;
      _message = null;
      _confirmDelete = false;
      _watchResign();
      _loadPortrait();
    }
  }

  @override
  void dispose() {
    _scrollTargets?.unregister(_contentScroll);
    _contentScroll.dispose();
    _resignClock?.cancel();
    super.dispose();
  }

  void _resetScroll() {
    if (_contentScroll.hasClients) _contentScroll.jumpTo(0);
  }

  void _loadPortrait() {
    final url = widget.url;
    if (url.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.url != url) return;
      final model = AppScope.of(context);
      try {
        await model.loadInstancePortrait(url);
      } catch (error) {
        if (!mounted ||
            widget.url != url ||
            model.portraitOf(url) != null ||
            _pending != null) {
          return;
        }
        setState(() => _failure = '$error');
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
    final commands = signedIn && target?.managesPeers == true;
    final peer = model.peers[url];
    final canModeratePeer =
        !current &&
        widget.initialSection == 'peer-moderation' &&
        target?.signedIn == true &&
        target?.managesPeers == true &&
        peer != null;
    final portrait = model.portraitOf(url);
    final federation = model.portraitOf(target?.url ?? '')?.federation != false;
    final active = switch (_section) {
      'overview' || 'icon' => 'overview',
      'dashboard' when commands => 'dashboard',
      'resources' when owner => 'dashboard-history',
      'users-directory' when signedIn => 'users-directory',
      'ops' when commands => 'ops',
      'settings' when owner => 'instance',
      'settings' when commands => 'ops',
      'moderation' when commands => 'moderation',
      'peer-moderation' when canModeratePeer => 'peer-moderation',
      final category when owner && settingCategory(category) != null =>
        category,
      _ => 'overview',
    };
    final settingsCategory = settingCategory(active);
    final navigationActive =
        active == 'resource-limits' || active == 'dashboard-history'
        ? 'dashboard'
        : settingsCategory == null
        ? active
        : 'settings';
    final options = _navigation(
      language,
      signedIn: signedIn,
      owner: owner,
      commands: commands,
      canModeratePeer: canModeratePeer,
    );
    final session = (target?.url, target?.userUuid);
    final content = switch (active) {
      'users-directory' => UsersPage(
        key: ValueKey(session),
        scope: scaleTickMax,
        embedded: true,
        onDirectoryNavigation: _resetScroll,
      ),
      'dashboard' || 'dashboard-history' => KeyedSubtree(
        key: _dashboardRegion,
        child: InstanceDashboardContent(
          key: ValueKey((session, active, target?.role)),
          owner: owner,
          scrollController: _contentScroll,
          showLimits: active == 'dashboard-history',
          onLimits: () => _select('resource-limits'),
        ),
      ),
      'ops' => InstanceOperations(key: ValueKey(session)),
      'moderation' => InstancePeersPage(key: ValueKey(session)),
      'peer-moderation' when canModeratePeer => _moderation(
        language,
        peer,
        federation,
      ),
      'overview' => _overview(
        model,
        language,
        portrait,
        peer,
        current: current,
      ),
      _ => _settingsPanel(language, active, session),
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
    final feedback = _feedback(language);
    final dashboard = active == 'dashboard' || active == 'dashboard-history';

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
      return SingleChildScrollView(
        controller: _contentScroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [...feedback, ?portrait, content],
        ),
      );
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerSignal: (event) => forwardWorkspaceWheel(_contentScroll, event),
      child: _InstanceScrollbar(
        controller: _contentScroll,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: LayoutBuilder(
            builder: (context, viewport) {
              final short = viewport.maxHeight < 300;
              return WorkspacePage(
                title: url.isEmpty
                    ? localized(language, 'Инстанс', 'Instance')
                    : instanceHost(url),
                primaryAction: url.isEmpty
                    ? null
                    : _favorite(model, language, current),
                compactActions: [
                  if (url.isNotEmpty)
                    _favorite(model, language, current, iconOnly: true),
                ],
                onBack: short ? null : () => popOrHome(context),
                scrollable: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxHeight < 70) return pageContent();
                    if (constraints.maxWidth < detailSideMinWidth) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          _compactNavigation(
                            language,
                            options,
                            navigationActive,
                          ),
                          Expanded(
                            child: pageContent(
                              portrait: active == 'overview' ? image : null,
                            ),
                          ),
                        ],
                      );
                    }
                    return DetailLayout(
                      side: WorkspaceWheelRegion(
                        onWheel: (event) =>
                            forwardWorkspaceWheel(_contentScroll, event),
                        child: SingleChildScrollView(
                          primary: false,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              ?image,
                              _sideNavigation(options, navigationActive),
                            ],
                          ),
                        ),
                      ),
                      content: pageContent(),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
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
      busy: _pending == operation,
      onPressed: _pending == null
          ? () => _run(
              operation,
              current
                  ? model.clearTarget
                  : () => model.selectTarget(widget.url),
            )
          : null,
    );
  }

  Widget _address(String url, String language) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      Flexible(
        child: SelectableText(
          url,
          style: const TextStyle(color: workspaceSecondary),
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
                () => Clipboard.setData(ClipboardData(text: url)),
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
    final tag = current
        ? localized(language, 'Избранный инстанс', 'Favorite instance')
        : peer == null
        ? null
        : trustLabel(language, peer.trust);
    return DetailPortrait(
      key: const ValueKey('instance-portrait'),
      portrait: _avatar(model, language, owner),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          if (owner)
            const Text(
              'PNG · $iconSide × $iconSide',
              style: TextStyle(color: workspaceSecondary),
            ),
          if (tag != null)
            WorkspaceStatus(
              label: tag,
              tone: current
                  ? WorkspaceStatusTone.success
                  : trustStatusTone(peer!.trust),
            ),
          if (role != null || version != null)
            Text(
              [
                if (role != null) roleLabel(language, role),
                if (version != null) 'v$version',
              ].join(' · '),
              style: const TextStyle(color: workspaceSecondary),
            ),
        ],
      ),
    );
  }

  List<_Section> _navigation(
    String language, {
    required bool signedIn,
    required bool owner,
    required bool commands,
    required bool canModeratePeer,
  }) => [
    (
      id: 'overview',
      label: localized(language, 'Обзор', 'Overview'),
      icon: 'assets/icons/objects/instance.svg',
    ),
    if (signedIn)
      (
        id: 'users-directory',
        label: localized(language, 'Пользователи инстанса', 'Instance users'),
        icon: 'assets/icons/objects/users.svg',
      ),
    if (commands)
      (
        id: 'ops',
        label: localized(language, 'Команды', 'Commands'),
        icon: 'assets/icons/objects/terminal.svg',
      ),
    if (commands)
      (
        id: 'dashboard',
        label: localized(language, 'Панель мониторинга', 'Dashboard'),
        icon: 'assets/icons/sections/panel.svg',
      ),
    if (commands || canModeratePeer)
      (
        id: commands ? 'moderation' : 'peer-moderation',
        label: localized(language, 'Модерация', 'Moderation'),
        icon: 'assets/icons/actions/admin.svg',
      ),
    if (owner)
      (
        id: 'settings',
        label: localized(language, 'Настройки', 'Settings'),
        icon: 'assets/icons/actions/settings.svg',
      ),
  ];

  Widget _settingsPanel(
    String language,
    String active,
    (String?, String?) session,
  ) {
    final content = InstanceSettingsContent(
      key: ValueKey(session),
      categoryId: active,
    );
    final groupId = _rootCategory(active);
    if (groupId == null) return content;
    final group = settingCategory(groupId)!;
    final settings = AppScope.of(context).targetSettings;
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
                  for (final id in ownerSettingSections)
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
    label: phrase(language, category.titles),
    hint: 'instance-sections',
    selected: selected,
    onPressed: () => _select(category.id),
  );

  Widget _compactNavigation(
    String language,
    List<_Section> options,
    String active,
  ) {
    final label = localized(language, 'Раздел инстанса', 'Instance section');
    return HintTarget(
      id: 'instance-sections',
      title: label,
      color: networkColor,
      child: WorkspaceSelect<String>(
        key: const ValueKey('instance-sections'),
        label: label,
        value: active,
        options: [
          for (final option in options)
            WorkspaceSelectOption(option.id, option.label),
        ],
        onChanged: _select,
      ),
    );
  }

  Widget _sideNavigation(List<_Section> options, String active) =>
      WorkspaceSurface(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 3,
          children: [
            for (final option in options)
              HintTarget(
                id: switch (option.id) {
                  'dashboard' || 'moderation' => option.id,
                  'peer-moderation' => 'peer',
                  _ => 'instance-sections',
                },
                title: option.label,
                color: networkColor,
                child: Semantics(
                  selected: active == option.id,
                  child: TextButton(
                    key: ValueKey('instance-section-${option.id}'),
                    onPressed: () => _select(option.id),
                    style: TextButton.styleFrom(
                      alignment: AlignmentDirectional.centerStart,
                      foregroundColor: active == option.id
                          ? networkColor
                          : workspaceSecondary,
                      backgroundColor: active == option.id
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
                            active == option.id ? networkColor : hexMuted,
                            BlendMode.srcIn,
                          ),
                        ),
                        Expanded(child: Text(option.label)),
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
    PeerHead? peer, {
    required bool current,
  }) {
    final url = widget.url;
    if (url.isEmpty) {
      return WorkspaceSurface(
        padding: const EdgeInsets.all(18),
        child: Text(
          localized(language, 'Инстанс не выбран', 'No instance selected'),
        ),
      );
    }
    final cooling = current ? model.resignCooldownLeft(url) : Duration.zero;
    final metrics = [
      (localized(language, 'Пользователи', 'Users'), portrait?.users),
      (localized(language, 'Аппараты', 'Units'), portrait?.units),
      (localized(language, 'Репозитории', 'Repositories'), portrait?.repos),
    ];
    final testStatus = portrait?.testsStatus;
    final testPercent = portrait?.testsPercent;
    final ping = peer?.lastPing;
    final successCount = peer?.consecutiveSuccessCount ?? 0;
    final pollingStatus = peer?.collectionStatus;
    final tiles = [
      DetailSection(
        key: const ValueKey('instance-overview-statistics'),
        title: localized(language, 'Статистика', 'Statistics'),
        child: Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (final (label, count) in metrics)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${count ?? '—'}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    label,
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                ],
              ),
          ],
        ),
      ),
      if (testStatus != null || testPercent != null)
        DetailSection(
          key: const ValueKey('instance-overview-tests'),
          title: localized(
            language,
            'Интеграционные тесты',
            'Integration tests',
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (testPercent != null)
                Text(
                  '${testPercent.round()}%',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              if (testStatus != null)
                WorkspaceStatus(
                  label: integrationTestStatusLabel(language, testStatus),
                  tone: WorkspaceStatusTone.fromResult(testStatus),
                ),
            ],
          ),
        ),
      if (portrait != null) ?_instanceFeatures(language, portrait),
      if (ping != null || successCount > 0 || pollingStatus != null)
        DetailSection(
          title: localized(
            language,
            'Связь с инстансом',
            'Instance connection',
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              if (ping != null)
                Text(
                  '${localized(language, 'Пинг', 'Ping')}: ${ping.round()} ${localized(language, 'мс', 'ms')}',
                ),
              if (successCount > 0)
                Text(
                  '${localized(language, 'Успешные опросы подряд', 'Consecutive successful polls')}: $successCount',
                ),
              if (pollingStatus != null) ...[
                Text(localized(language, 'Статус опроса', 'Polling status')),
                WorkspaceStatus(
                  label: switch (pollingStatus) {
                    'Success' => localized(language, 'Успешно', 'Succeeded'),
                    'Timeout' => localized(
                      language,
                      'Время ожидания истекло',
                      'Timed out',
                    ),
                    'Blocking' => trustLabel(language, pollingStatus),
                    'Error' => localized(language, 'Ошибка', 'Error'),
                    _ => pollingStatus,
                  },
                  tone: switch (pollingStatus) {
                    'Timeout' => WorkspaceStatusTone.warning,
                    'Blocking' => WorkspaceStatusTone.error,
                    _ => WorkspaceStatusTone.fromResult(pollingStatus),
                  },
                ),
              ],
            ],
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          spacing: 12,
          overflowSpacing: 8,
          overflowAlignment: OverflowBarAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                localized(language, 'Обзор инстанса', 'Instance overview'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            _address(url, language),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 14.0;
            final width = constraints.maxWidth;
            final columns = switch (width) {
              >= 850 when tiles.length == 3 => 3,
              >= 600 => 2,
              _ => 1,
            };
            if (columns == 1) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: tiles,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                for (var start = 0; start < tiles.length; start += columns)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: gap,
                      children: [
                        for (final tile in tiles.skip(start).take(columns))
                          Expanded(child: tile),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        if (current || portrait?.telegram == true)
          DetailSection(
            title: localized(
              language,
              'Управление инстансом',
              'Manage instance',
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (portrait?.telegram == true)
                  _action(
                    'telegram',
                    localized(language, 'Телеграм бот', 'Telegram Bot'),
                    () => _telegram(language, model),
                    primary: true,
                  ),
                if (current && model.vault.hasKey)
                  _action(
                    'identity',
                    cooling > Duration.zero
                        ? '${localized(language, 'Перезайти', 'Sign in again')} (${cooldownClock(cooling)})'
                        : localized(language, 'Перезайти', 'Sign in again'),
                    cooling > Duration.zero ? null : () => _resign(model),
                  ),
                if (current && !model.vault.hasKey)
                  _action(
                    'identity',
                    localized(language, 'Войти в аккаунт', 'Sign in'),
                    () => context.push('/people'),
                    primary: true,
                  ),
              ],
            ),
          ),
        if (portrait != null &&
            (portrait.email.isNotEmpty ||
                portrait.telegramContact.isNotEmpty ||
                portrait.license.isNotEmpty))
          DetailSection(
            title: localized(
              language,
              'Контакты и лицензия',
              'Contact and license',
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (portrait.email.isNotEmpty) SelectableText(portrait.email),
                if (portrait.telegramContact.isNotEmpty)
                  SelectableText(portrait.telegramContact),
                if (portrait.license.isNotEmpty)
                  SelectableText(portrait.license),
              ],
            ),
          ),
      ],
    );
  }

  Widget? _instanceFeatures(String language, InstancePortrait portrait) {
    final features = <(String, bool?)>[
      ('DataPipe', portrait.datapipe),
      (localized(language, 'Федерация', 'Federation'), portrait.federation),
      (
        localized(language, 'Уведомления', 'Notifications'),
        portrait.notifications,
      ),
      ('Prometheus', portrait.prometheus),
      ('Telegram', portrait.telegram),
    ];
    if (!features.any((item) => item.$2 != null)) return null;
    return DetailSection(
      key: const ValueKey('instance-overview-flags'),
      title: localized(language, 'Флаги', 'Feature flags'),
      child: Wrap(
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
      onPick: enabled ? () => _pickAvatar(model, language) : null,
      onDrop: enabled ? (read) => _dropAvatar(model, language, read) : null,
    );
  }

  List<Widget> _feedback(String language) => [
    if (_failure case final failure?)
      CatalogError(language: language, error: failure),
    if (_message case final message?)
      WorkspaceStatus(
        label: message,
        tone: WorkspaceStatusTone.success,
        live: true,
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
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              WorkspaceStatus(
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

  Future<void> _pickAvatar(AppModel model, String language) async {
    final session = model.target;
    await _run('avatar', () async {
      final bytes = await model.files.pick(
        dialogTitle: localized(
          language,
          'Картинка инстанса',
          'Instance picture',
        ),
      );
      if (bytes != null && await _uploadAvatar(bytes, model, session)) {
        _showAvatarSaved(language);
      }
    });
  }

  Future<void> _dropAvatar(
    AppModel model,
    String language,
    Future<Uint8List> Function() read,
  ) async {
    final session = model.target;
    await _run('avatar', () async {
      final bytes = await read();
      if (await _uploadAvatar(bytes, model, session)) {
        _showAvatarSaved(language);
      }
    });
  }

  Future<bool> _uploadAvatar(
    Uint8List bytes,
    AppModel model,
    InstanceRecord? session,
  ) async {
    if (!mounted ||
        !identical(session, model.target) ||
        session?.url != widget.url ||
        session?.signedIn != true ||
        session?.ownsInstance != true) {
      return false;
    }
    final problem = iconProblem(bytes);
    if (problem != null) {
      throw LocalFailure(
        iconProblemText(problem, 'ru') ?? problem,
        iconProblemText(problem, 'en') ?? problem,
      );
    }
    await model.setInstanceIcon(bytes);
    return mounted && identical(session, model.target);
  }

  void _showAvatarSaved(String language) {
    setState(
      () => _message = localized(language, 'Аватар сохранён', 'Avatar saved'),
    );
  }

  Future<void> _resign(AppModel model) async {
    final url = widget.url;
    if (model.target?.url != url ||
        model.resignCooldownLeft(url) != Duration.zero) {
      return;
    }
    await _run('identity', () => model.resign(url));
    _watchResign();
  }

  Future<void> _telegram(String language, AppModel model) async {
    final url = widget.url;
    if (!model.vault.hasKey) {
      final botUrl = model.portraitOf(url)?.telegramBot ?? '';
      if (botUrl.isNotEmpty) {
        await _run('telegram', () => model.openExternal(Uri.parse(botUrl)));
      } else {
        setState(
          () => _failure = const LocalFailure('Нет ключа', 'No key').toString(),
        );
      }
      return;
    }
    await _run('telegram', () async {
      final link = await model.verificationLink(url);
      await model.openExternal(Uri.parse(link));
    });
  }

  void _watchResign() {
    _resignClock?.cancel();
    if (!mounted ||
        AppScope.of(context).resignCooldownLeft(widget.url) == Duration.zero) {
      _resignClock = null;
      return;
    }
    _resignClock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (AppScope.of(context).resignCooldownLeft(widget.url) ==
          Duration.zero) {
        _resignClock?.cancel();
        _resignClock = null;
      }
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

String? _rootCategory(String active) {
  for (final id in ownerSettingSections) {
    if (id == active || settingCategory(id)?.links.contains(active) == true) {
      return id;
    }
  }
  return null;
}
