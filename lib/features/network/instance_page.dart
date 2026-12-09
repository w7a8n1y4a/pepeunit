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
import '../account/error_reader.dart';
import '../workspace/avatar_editor.dart';
import '../workspace/workspace_page.dart';
import 'instance_operations.dart';
import 'instance_resources_page.dart';
import 'instance_settings_content.dart';
import 'network_chrome.dart';

typedef _Section = ({
  String id,
  String label,
  String? icon,
  bool child,
  bool heading,
});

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
  final _contentScroll = ScrollController();
  String? _pending;
  String? _failure;
  String? _message;
  var _confirmDelete = false;
  Timer? _resignClock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _watchResign());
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
    }
  }

  @override
  void dispose() {
    _contentScroll.dispose();
    _resignClock?.cancel();
    super.dispose();
  }

  void _resetScroll() {
    if (_contentScroll.hasClients) _contentScroll.jumpTo(0);
  }

  void _select(String id) {
    if (id == 'users-directory') {
      context.push('/peers/users');
      return;
    }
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
    final canModerate =
        !current &&
        target?.signedIn == true &&
        target?.managesPeers == true &&
        peer != null;
    final portrait = model.portraitOf(url);
    final federation = model.portraitOf(target?.url ?? '')?.federation != false;
    final active = switch (_section) {
      'overview' || 'icon' => 'overview',
      'resources' when owner => 'resources',
      'ops' when commands => 'ops',
      'settings' when owner => 'instance',
      'settings' when commands => 'ops',
      'moderation' when canModerate => 'moderation',
      final category when owner && settingCategory(category) != null =>
        category,
      _ => 'overview',
    };
    final options = _navigation(
      language,
      active,
      signedIn: signedIn,
      owner: owner,
      commands: commands,
      canModerate: canModerate,
    );
    final session = (target?.url, target?.userUuid);
    final content = switch (active) {
      'resources' => InstanceResourcesContent(
        key: ValueKey(session),
        onLimits: () => _select('resource-limits'),
      ),
      'ops' => InstanceOperations(key: ValueKey(session)),
      'moderation' when canModerate => _moderation(language, peer, federation),
      'overview' => _overview(
        model,
        language,
        portrait,
        peer,
        current: current,
        signedIn: signedIn,
        owner: owner,
      ),
      _ => InstanceSettingsContent(key: ValueKey(session), categoryId: active),
    };

    return LayoutBuilder(
      builder: (context, viewport) {
        final short = viewport.maxHeight < 300;
        return WorkspacePage(
          title: url.isEmpty
              ? localized(language, 'Инстанс', 'Instance')
              : instanceHost(url),
          subtitle: url.isEmpty || short ? null : url,
          onBack: short ? null : () => popOrHome(context),
          scrollable: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final panel = Scrollbar(
                controller: _contentScroll,
                child: SingleChildScrollView(
                  controller: _contentScroll,
                  child: content,
                ),
              );
              if (constraints.maxHeight < 70) return panel;
              if (constraints.maxWidth < 750) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _compactNavigation(language, options, active),
                    const SizedBox(height: 12),
                    Expanded(child: panel),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 218, child: _sideNavigation(options, active)),
                  const SizedBox(width: 20),
                  Expanded(child: panel),
                ],
              );
            },
          ),
        );
      },
    );
  }

  List<_Section> _navigation(
    String language,
    String active, {
    required bool signedIn,
    required bool owner,
    required bool commands,
    required bool canModerate,
  }) {
    final settings = AppScope.of(context).targetSettings;
    final selectedGroup = _rootCategory(active);
    return [
      (
        id: 'overview',
        label: localized(language, 'Обзор', 'Overview'),
        icon: 'assets/icons/objects/instance.svg',
        child: false,
        heading: false,
      ),
      if (signedIn)
        (
          id: 'users-directory',
          label: localized(language, 'Пользователи инстанса', 'Instance users'),
          icon: 'assets/icons/objects/users.svg',
          child: false,
          heading: false,
        ),
      if (commands)
        (
          id: 'ops',
          label: localized(language, 'Команды', 'Commands'),
          icon: 'assets/icons/objects/terminal.svg',
          child: false,
          heading: false,
        ),
      if (owner)
        (
          id: 'resources',
          label: localized(language, 'Ресурсы', 'Resources'),
          icon: 'assets/icons/status/info.svg',
          child: false,
          heading: false,
        ),
      if (canModerate)
        (
          id: 'moderation',
          label: localized(language, 'Модерация', 'Moderation'),
          icon: 'assets/icons/actions/admin.svg',
          child: false,
          heading: false,
        ),
      if (owner) ...[
        (
          id: '',
          label: localized(language, 'Настройки', 'Settings'),
          icon: null,
          child: false,
          heading: true,
        ),
        for (final id in ownerSettingSections)
          if (settingCategory(id) case final group?) ...[
            (
              id: group.id,
              label: phrase(language, group.titles),
              icon: group.icon,
              child: false,
              heading: false,
            ),
            if (selectedGroup == group.id)
              for (final link in group.links)
                if (settingCategory(link) case final child?)
                  if (link == active ||
                      (settings != null && settingSectionOpen(child, settings)))
                    (
                      id: child.id,
                      label: phrase(language, child.titles),
                      icon: null,
                      child: true,
                      heading: false,
                    ),
          ],
        if (active == 'resource-limits')
          (
            id: 'resource-limits',
            label: phrase(language, settingCategory(active)!.titles),
            icon: 'assets/icons/status/flag.svg',
            child: false,
            heading: false,
          ),
      ],
    ];
  }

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
      child: WorkspaceSurface(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Semantics(
          label: label,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: const ValueKey('instance-sections'),
              isExpanded: true,
              value: active,
              onChanged: (id) {
                if (id != null && id.isNotEmpty) _select(id);
              },
              items: [
                for (final option in options)
                  DropdownMenuItem(
                    value: option.id,
                    enabled: !option.heading,
                    child: Padding(
                      padding: EdgeInsets.only(left: option.child ? 16 : 0),
                      child: Text(
                        option.label,
                        style: option.heading
                            ? const TextStyle(
                                color: workspaceSecondary,
                                fontWeight: FontWeight.w700,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sideNavigation(List<_Section> options, String active) =>
      WorkspaceSurface(
        padding: const EdgeInsets.all(6),
        child: ListView(
          primary: false,
          padding: EdgeInsets.zero,
          children: [
            for (final option in options)
              if (option.heading)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 7),
                  child: Semantics(
                    header: true,
                    child: Text(
                      option.label,
                      style: const TextStyle(
                        color: workspaceSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              else
                HintTarget(
                  id: 'instance-sections',
                  title: option.label,
                  color: networkColor,
                  child: Semantics(
                    selected: active == option.id,
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: 3,
                        left: option.child ? 21 : 0,
                      ),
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
                          children: [
                            if (option.icon case final icon?) ...[
                              SvgPicture.asset(
                                icon,
                                width: 18,
                                height: 18,
                                colorFilter: ColorFilter.mode(
                                  active == option.id ? networkColor : hexMuted,
                                  BlendMode.srcIn,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(child: Text(option.label)),
                          ],
                        ),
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
    required bool signedIn,
    required bool owner,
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
    final version = portrait?.version;
    final role = signedIn ? model.target?.role : null;
    final tag = current
        ? localized(language, 'Текущий инстанс', 'Current instance')
        : peer == null
        ? null
        : trustLabel(language, peer.trust);
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          localized(language, 'Обзор инстанса', 'Instance overview'),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        if (version != null || tag != null) ...[
          const SizedBox(height: 6),
          Text(
            [?tag, if (version != null) 'v$version'].join(' · '),
            style: const TextStyle(color: workspaceSecondary),
          ),
        ],
        if (role != null) ...[
          const SizedBox(height: 5),
          Text(roleLabel(language, role)),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!current)
              _action(
                'target',
                localized(language, 'Сделать избранным', 'Make favorite'),
                () => _run('target', () => model.selectTarget(url)),
                primary: true,
              ),
            if (current && !model.vault.hasKey)
              _action(
                'identity',
                localized(language, 'Войти в аккаунт', 'Sign in'),
                () => context.push('/people'),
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
            if (portrait?.telegram == true)
              _action(
                'telegram',
                localized(language, 'Телеграм бот', 'Telegram Bot'),
                () => _telegram(language, model),
              ),
            _action(
              'button-copy',
              localized(language, 'Скопировать адрес', 'Copy address'),
              () async {
                await Clipboard.setData(ClipboardData(text: url));
                if (mounted && widget.url == url) {
                  setState(
                    () => _message = localized(
                      language,
                      'Адрес скопирован',
                      'Address copied',
                    ),
                  );
                }
              },
            ),
            if (current)
              _action(
                'clear',
                localized(language, 'Снять выбор', 'Clear selection'),
                () => _run('clear', model.clearTarget),
              ),
          ],
        ),
      ],
    );
    final metrics = <({String label, int? count})>[
      (
        label: localized(language, 'Пользователи', 'Users'),
        count: portrait?.users,
      ),
      (label: localized(language, 'Аппараты', 'Units'), count: portrait?.units),
      (
        label: localized(language, 'Репозитории', 'Repositories'),
        count: portrait?.repos,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._feedback(language),
        WorkspaceSurface(
          padding: const EdgeInsets.all(18),
          color: networkColor.withValues(alpha: .45),
          child: LayoutBuilder(
            builder: (context, box) {
              final avatar = _avatar(model, language, owner);
              if (box.maxWidth < 580) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [avatar, const SizedBox(height: 16), identity],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  avatar,
                  const SizedBox(width: 22),
                  Expanded(child: identity),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        WorkspaceSurface(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                localized(language, 'Сводка', 'Summary'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 28,
                runSpacing: 12,
                children: [
                  for (final metric in metrics)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${metric.count ?? '—'}',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          metric.label,
                          style: const TextStyle(color: workspaceSecondary),
                        ),
                      ],
                    ),
                ],
              ),
              if (portrait?.testsStatus != null || peer?.lastPing != null) ...[
                const SizedBox(height: 12),
                if (portrait?.testsStatus case final status?)
                  Text(
                    '${localized(language, 'Тесты', 'Tests')}: $status'
                    '${portrait?.testsPercent == null ? '' : ' · ${portrait!.testsPercent!.round()}%'}',
                  ),
                if (peer?.lastPing case final ping?)
                  Text(
                    '${localized(language, 'Пинг', 'Ping')}: ${ping.round()} ${localized(language, 'мс', 'ms')}',
                  ),
                if (peer != null && peer.consecutiveSuccessCount > 0)
                  Text(
                    '${localized(language, 'Успешные опросы подряд', 'Consecutive successful polls')}: ${peer.consecutiveSuccessCount}',
                  ),
                if (peer?.collectionStatus case final status?)
                  Text(
                    '${localized(language, 'Статус опроса', 'Polling status')}: $status',
                  ),
              ],
              if (portrait != null) _instanceFeatures(language, portrait),
            ],
          ),
        ),
        if (portrait != null &&
            (portrait.email.isNotEmpty ||
                portrait.telegramContact.isNotEmpty ||
                portrait.license.isNotEmpty)) ...[
          const SizedBox(height: 14),
          WorkspaceSurface(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  localized(
                    language,
                    'Контакты и лицензия',
                    'Contact and license',
                  ),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (portrait.email.isNotEmpty) SelectableText(portrait.email),
                if (portrait.telegramContact.isNotEmpty)
                  SelectableText(portrait.telegramContact),
                if (portrait.license.isNotEmpty)
                  SelectableText(portrait.license),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _instanceFeatures(String language, InstancePortrait portrait) {
    final features = <(String, bool?)>[
      ('DataPipe', portrait.datapipe),
      (localized(language, 'Федерация', 'Federation'), portrait.federation),
      ('Grafana', portrait.grafana),
      (
        localized(language, 'Уведомления', 'Notifications'),
        portrait.notifications,
      ),
      ('Prometheus', portrait.prometheus),
      ('Telegram', portrait.telegram),
    ];
    if (!features.any((item) => item.$2 != null)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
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
    if (_failure case final failure?) ...[
      WorkspaceSurface(
        color: errorColor.withValues(alpha: .65),
        padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
        child: ErrorCell(
          message: describeFailure(failure, language),
          detail: LocalFailure.read(failure) == null ? failure : null,
          copyLabel: localized(language, 'Скопировать', 'Copy'),
        ),
      ),
      const SizedBox(height: 12),
    ],
    if (_message case final message?) ...[
      Semantics(
        liveRegion: true,
        child: Text(message, style: const TextStyle(color: addColor)),
      ),
      const SizedBox(height: 12),
    ],
  ];

  Widget _moderation(String language, PeerHead peer, bool federation) {
    final model = AppScope.of(context);
    final url = widget.url;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._feedback(language),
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
              Text(trustLabel(language, peer.trust)),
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

String? _rootCategory(String active) {
  for (final id in ownerSettingSections) {
    if (id == active || settingCategory(id)?.links.contains(active) == true) {
      return id;
    }
  }
  return null;
}
