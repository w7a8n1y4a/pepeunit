import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../account/alerts.dart';
import '../../account/icon_file.dart';
import '../../account/key_mark.dart';
import '../../account/login_name.dart';
import '../../account/secret_key_file.dart';
import '../../app_scope.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../instances/instance.dart';
import '../../locale/failure.dart';
import '../../locale/languages.dart';
import '../../navigation/back.dart';
import '../../navigation/sections.dart';
import '../workspace/avatar_editor.dart';
import '../workspace/catalog_page.dart';
import '../workspace/detail_layout.dart';
import '../workspace/detail_tabs.dart';
import '../workspace/workspace_page.dart';
import 'account_transfer_panel.dart';
import 'error_reader.dart';
import 'profile_overview.dart';
import 'profile_preferences.dart';

enum ProfileSection {
  overview('Обзор', 'Overview', Icons.dashboard_outlined),
  monitoring('Мониторинг', 'Monitoring', Icons.monitor_heart_outlined),
  identity('Настройки', 'Settings', Icons.manage_accounts_outlined),
  notifications('Уведомления', 'Notifications', Icons.notifications_outlined),
  application('Приложение', 'Application', Icons.tune),
  sync('Обмен профилем', 'Profile sync', Icons.sync),
  transfer(
    'Перенос аккаунта',
    'Account transfer',
    Icons.drive_file_move_outline,
  );

  const ProfileSection(this.ru, this.en, this.icon);
  final String ru;
  final String en;
  final IconData icon;
  String label(String language) => localized(language, ru, en);
}

enum _ProfileAction { avatar, login, send, receive, download, signOut }

class AccountProfilePage extends StatefulWidget {
  const AccountProfilePage({this.section = ProfileSection.overview, super.key});

  final ProfileSection section;

  @override
  State<AccountProfilePage> createState() => _AccountProfilePageState();
}

class _AccountProfilePageState extends State<AccountProfilePage> {
  final _login = TextEditingController();
  final _contentScroll = ScrollController();
  late ProfileSection _section = widget.section;
  String _savedLogin = '';
  String? _identity;
  _ProfileAction? _pending;
  ({_ProfileAction action, String text, bool ok, String? detail})? _feedback;
  String? _avatarProblem;
  Timer? _cooldown;

  bool get _dirty => _login.text != _savedLogin;
  bool get _busy => _pending != null;
  bool get _maySave => !_busy && _dirty && loginStorable(_login.text);

  void _select(ProfileSection section) {
    if (section == _section) return;
    if (_contentScroll.hasClients) _contentScroll.jumpTo(0);
    setState(() => _section = section);
  }

  @override
  void didUpdateWidget(AccountProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.section != oldWidget.section) _section = widget.section;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = AppScope.of(context);
    final login = model.vault.login;
    final identity = model.vault.publicKey;
    if (login != _savedLogin || identity != _identity) {
      if (!_dirty || identity != _identity) _putLogin(login);
      _identity = identity;
      _savedLogin = login;
    }
    _watchCooldown();
  }

  @override
  void dispose() {
    _cooldown?.cancel();
    _contentScroll.dispose();
    _login.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final hash = publicKeyHashFromBase64(model.vault.publicKey);
    final key = hash == null ? null : shortKeyHash(hash);
    final png = iconBytes(model.vault.iconPng);
    final target = model.target;
    final host = target == null ? null : instanceHost(target.url);
    final navigation = DetailTabs<ProfileSection>(
      label: localized(language, 'Раздел профиля', 'Profile section'),
      value: _section,
      tabs: [
        for (final section in ProfileSection.values)
          DetailTab(
            value: section,
            label: section.label(language),
            hint: 'profile-tab-${section.name}',
            icon: section.icon,
            accent: section == _section ? peopleColor : null,
          ),
      ],
      onChanged: _select,
    );
    Widget downloadKey({bool compact = false}) => _button(
      localized(language, 'Скачать ключ', 'Download key'),
      'key',
      !_busy ? _download : null,
      icon: Icons.key_outlined,
      primary: true,
      iconOnly: compact,
    );
    Widget signOut({bool compact = false}) => _button(
      localized(language, 'Выход', 'Sign out'),
      'signout',
      !_busy ? () => _run(_ProfileAction.signOut, model.signOut) : null,
      icon: Icons.logout,
      primary: true,
      danger: true,
      iconOnly: compact,
    );
    return WorkspacePage(
      title: localized(language, 'Профиль', 'Profile'),
      onBack: () => popOrHome(context),
      maxWidth: 1050,
      actions: [downloadKey()],
      primaryAction: signOut(),
      compactActions: [downloadKey(compact: true), signOut(compact: true)],
      scrollable: false,
      child: DetailViewport(
        controller: _contentScroll,
        side: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [_avatar(language, png, key), navigation.sidebar()],
        ),
        compactNavigation: navigation.selector(
          key: const ValueKey('profile-sections'),
          hintColor: peopleColor,
        ),
        content: (context, bounds, compact) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (_feedbackFor(language, const {
                  _ProfileAction.download,
                  _ProfileAction.signOut,
                  _ProfileAction.avatar,
                })
                case final feedback?)
              WorkspaceSurface(
                padding: const EdgeInsets.all(14),
                child: feedback,
              ),
            if (compact && _section == ProfileSection.overview)
              _avatar(language, png, key),
            switch (_section) {
              ProfileSection.overview ||
              ProfileSection.monitoring => ProfileOverview(
                key: ValueKey((
                  target?.url,
                  target?.userUuid,
                  model.signedIn,
                  model.federationApiAvailable,
                )),
                monitoring: _section == ProfileSection.monitoring,
                publicKeyHash: hash,
              ),
              ProfileSection.identity => _identityPanel(
                language,
                inlineSave: bounds.maxWidth >= 396,
              ),
              ProfileSection.notifications => ProfileNotifications(
                enabled: !_busy,
              ),
              ProfileSection.application => const ProfileApplication(),
              ProfileSection.sync => _transferPanel(
                language,
                host,
                compact: bounds.maxWidth < 356,
              ),
              ProfileSection.transfer
                  when model.signedIn && model.federationApiAvailable =>
                AccountTransferPanel(
                  key: ValueKey((target?.url, target?.userUuid)),
                ),
              ProfileSection.transfer => _transferUnavailable(language),
            },
          ],
        ),
      ),
    );
  }

  Widget _transferUnavailable(String language) => DetailSection(
    title: ProfileSection.transfer.label(language),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(
          localized(
            language,
            'Для переноса аккаунта войдите на инстанс версии 1.7 или новее.',
            'Sign in to an instance running version 1.7 or later to transfer your account.',
          ),
        ),
        CatalogButton(
          label: localized(language, 'Выбрать инстанс', 'Choose instance'),
          icon: Icons.dns_outlined,
          hint: 'shell-instance',
          onPressed: () => context.go('/peers/search'),
        ),
      ],
    ),
  );

  Widget _avatar(String language, Uint8List? bytes, String? fingerprint) =>
      DetailPortrait(
        key: const ValueKey('profile-portrait'),
        portrait: AvatarEditor(
          image: bytes,
          icon: 'assets/icons/sections/account.svg',
          language: language,
          hint: 'profile-avatar',
          busy: _pending == _ProfileAction.avatar,
          onPick: !_busy ? _pickAvatar : null,
          onDrop: !_busy ? _changeAvatar : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            const Text(
              'PNG · $iconSide × $iconSide',
              style: TextStyle(color: workspaceSecondary),
            ),
            if (fingerprint != null)
              SelectableText(
                fingerprint,
                style: const TextStyle(
                  color: workspaceSecondary,
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                ),
              ),
            if (iconProblemText(_avatarProblem, language) case final problem?)
              Semantics(
                liveRegion: true,
                child: Text(problem, style: const TextStyle(color: errorColor)),
              ),
          ],
        ),
      );

  Widget _identityPanel(String language, {required bool inlineSave}) {
    final title = localized(language, 'Логин', 'Login');
    final save = localized(language, 'Сохранить', 'Save');
    final reset = localized(language, 'Сбросить', 'Reset');
    final invalid = !loginStorable(_login.text);
    final input = HintTarget(
      id: 'profile-login',
      title: title,
      color: workspaceSecondary,
      child: Semantics(
        label: title,
        child: TextField(
          key: const ValueKey('login-field'),
          controller: _login,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (_maySave) _saveLogin();
          },
          onChanged: (_) => setState(() => _feedback = null),
          decoration: profileInputDecoration(
            context,
            hint: localized(
              language,
              'Латинские буквы, цифры, _ . -',
              'Latin letters, numbers, _ . -',
            ),
          ),
        ),
      ),
    );
    final saveButton = _button(
      save,
      'save',
      _maySave ? _saveLogin : null,
      primary: true,
      icon: _pending == _ProfileAction.login ? Icons.sync : Icons.check,
    );
    return WorkspaceSurface(
      key: const ValueKey('profile-identity'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (inlineSave)
            Row(
              spacing: 10,
              children: [
                Expanded(child: input),
                saveButton,
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                input,
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: saveButton,
                ),
              ],
            ),
          if (invalid)
            Text(
              localized(
                language,
                'Введите 4–20 символов. Допустимы латинские буквы, цифры, _ . -.',
                'Enter 4–20 characters. Use Latin letters, numbers, _ . -.',
              ),
              style: const TextStyle(color: errorColor),
            ),
          if (_dirty)
            _button(
              reset,
              'profile-reset',
              !_busy
                  ? () => setState(() {
                      _putLogin(_savedLogin);
                      _feedback = null;
                    })
                  : null,
            ),
          ?_feedbackFor(language, const {_ProfileAction.login}),
        ],
      ),
    );
  }

  Widget _transferPanel(
    String language,
    String? host, {
    required bool compact,
  }) {
    final model = AppScope.of(context);
    final cooldown = model.profileCooldownLeft;
    final canTransfer =
        !_busy && !_dirty && !model.profileLoading && host != null;
    final feedback = _feedbackFor(language, const {
      _ProfileAction.send,
      _ProfileAction.receive,
    });
    final buttons = [
      CatalogButton(
        label: localized(language, 'Отправить', 'Send'),
        semanticLabel: host == null
            ? localized(language, 'Отправить в избранный', 'Send to favorite')
            : localized(language, 'Отправить на $host', 'Send to $host'),
        icon: Icons.upload_outlined,
        hint: 'profile-send',
        fullWidth: true,
        onPressed: canTransfer && cooldown == Duration.zero
            ? () => _transfer(true, host)
            : null,
      ),
      CatalogButton(
        label: localized(language, 'Загрузить', 'Load'),
        semanticLabel: host == null
            ? localized(
                language,
                'Загрузить из избранного',
                'Load from favorite',
              )
            : localized(language, 'Загрузить с $host', 'Load from $host'),
        icon: Icons.download_outlined,
        hint: 'profile-receive',
        fullWidth: true,
        onPressed: canTransfer ? () => _transfer(false, host) : null,
      ),
    ];
    return WorkspaceSurface(
      key: const ValueKey('profile-transfer'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(
            localized(language, 'Обмен профилем', 'Profile sync'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            localized(
              language,
              model.legacyProfile
                  ? 'В версии 1.6 передаются логин, аватар и настройки уведомлений. Язык и часовой пояс остаются на устройстве.'
                  : 'При обмене передаются логин, аватар, настройки уведомлений, язык интерфейса и часовой пояс.',
              model.legacyProfile
                  ? 'Version 1.6 syncs your login, avatar and notifications. Language and time zone stay on this device.'
                  : 'Sync includes your login, avatar, notification settings, interface language and time zone.',
            ),
          ),
          if (host != null)
            Row(
              spacing: 8,
              children: [
                const Icon(
                  Icons.dns_outlined,
                  size: 16,
                  color: workspaceSecondary,
                ),
                Expanded(
                  child: Text(
                    host,
                    style: const TextStyle(color: workspaceSecondary),
                  ),
                ),
              ],
            ),
          if (compact)
            Column(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: buttons,
            )
          else
            Row(
              spacing: 8,
              children: [for (final button in buttons) Expanded(child: button)],
            ),
          if (model.profileLoading ||
              _pending == _ProfileAction.send ||
              _pending == _ProfileAction.receive)
            const LinearProgressIndicator(),
          ?feedback,
          if (feedback == null && model.profileLoadFailure != null)
            ErrorCell(
              message: localized(
                language,
                'Не удалось полностью загрузить профиль при входе.',
                'The profile could not be fully loaded at sign-in.',
              ),
              detail: model.profileLoadFailure,
              copyLabel: localized(language, 'Скопировать', 'Copy'),
            ),
          if (host == null || _dirty || cooldown > Duration.zero)
            Text(
              host == null
                  ? localized(
                      language,
                      'Выберите инстанс для обмена профилем.',
                      'Select an instance to sync the profile.',
                    )
                  : _dirty
                  ? localized(
                      language,
                      'Сохраните или сбросьте изменения логина.',
                      'Save or reset the login changes.',
                    )
                  : localized(
                      language,
                      'Повторная отправка через ${cooldownClock(cooldown)}',
                      'Send again in ${cooldownClock(cooldown)}',
                    ),
              style: const TextStyle(color: workspaceSecondary),
            ),
        ],
      ),
    );
  }

  Widget? _feedbackFor(String language, Set<_ProfileAction> actions) {
    final feedback = _feedback;
    if (feedback == null || !actions.contains(feedback.action)) return null;
    return feedback.ok
        ? WorkspaceStatus(
            label: feedback.text,
            tone: WorkspaceStatusTone.success,
            live: true,
          )
        : ErrorCell(
            message: feedback.text,
            detail: feedback.detail,
            copyLabel: localized(language, 'Скопировать', 'Copy'),
          );
  }

  Widget _button(
    String label,
    String hint,
    VoidCallback? onPressed, {
    IconData? icon,
    bool primary = false,
    bool danger = false,
    bool iconOnly = false,
  }) => CatalogButton(
    label: label,
    hint: hint,
    icon: icon,
    primary: primary,
    danger: danger,
    iconOnly: iconOnly,
    onPressed: onPressed,
  );

  void _putLogin(String login) {
    _login.value = TextEditingValue(
      text: login,
      selection: TextSelection.collapsed(offset: login.length),
    );
  }

  Future<void> _saveLogin() async {
    if (!_maySave) return;
    final model = AppScope.of(context);
    final language = model.vault.language;
    await _run(_ProfileAction.login, () async {
      await model.setLogin(_login.text);
      _showFeedback(
        localized(
          language,
          'Логин сохранён на устройстве.',
          'Login saved on this device.',
        ),
        ok: true,
      );
    });
  }

  Future<void> _transfer(bool send, String host) async {
    final model = AppScope.of(context);
    if (_dirty || model.target == null || (send && !model.canSendProfile)) {
      return;
    }
    await _run(send ? _ProfileAction.send : _ProfileAction.receive, () async {
      final report = await (send ? model.broadcast() : model.recall());
      if (!mounted) return;
      final language = model.vault.language;
      if (!send) {
        _savedLogin = model.vault.login;
        _putLogin(_savedLogin);
      }
      if (report.problems.isNotEmpty) {
        _showFeedback(report.problems.join('\n'), ok: false);
      } else if (report.empty) {
        _showFeedback(
          localized(
            language,
            'Инстанс недоступен.',
            'The instance is unavailable.',
          ),
          ok: false,
        );
      } else {
        _showFeedback(
          send
              ? localized(
                  language,
                  'Профиль отправлен на $host.',
                  'Profile sent to $host.',
                )
              : localized(
                  language,
                  'Профиль загружен с $host.',
                  'Profile loaded from $host.',
                ),
          ok: true,
        );
      }
      _watchCooldown();
    });
  }

  void _watchCooldown() {
    if (AppScope.of(context).profileCooldownLeft == Duration.zero) {
      _cooldown?.cancel();
      _cooldown = null;
      return;
    }
    _cooldown ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (AppScope.of(context).profileCooldownLeft == Duration.zero) {
        _cooldown?.cancel();
        _cooldown = null;
      }
    });
  }

  Future<void> _pickAvatar() {
    final model = AppScope.of(context);
    return _changeAvatar(
      () => model.files.pick(
        dialogTitle: localized(
          model.vault.language,
          'Выбрать аватар',
          'Choose an avatar',
        ),
      ),
    );
  }

  Future<void> _changeAvatar(Future<Uint8List?> Function() getBytes) async {
    final model = AppScope.of(context);
    final identity = model.vault.publicKey;
    await _run(_ProfileAction.avatar, () async {
      setState(() => _avatarProblem = null);
      final Uint8List? bytes;
      try {
        bytes = await getBytes();
      } catch (_) {
        if (mounted) setState(() => _avatarProblem = 'read');
        return;
      }
      if (!mounted || bytes == null || identity != model.vault.publicKey) {
        return;
      }
      final problem = iconProblem(bytes) ?? await _decodeAvatar(bytes);
      if (!mounted || identity != model.vault.publicKey) return;
      if (problem != null) {
        setState(() => _avatarProblem = problem);
        return;
      }
      await model.setIcon(bytes);
    });
  }

  Future<String?> _decodeAvatar(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final image = (await codec.getNextFrame()).image;
        final correctSize = image.width == iconSide && image.height == iconSide;
        image.dispose();
        return correctSize ? null : 'size';
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return 'png';
    }
  }

  Future<void> _download() {
    final model = AppScope.of(context);
    final encoded = model.vault.secretKey;
    if (encoded == null) return Future<void>.value();
    final language = model.vault.language;
    return _run(_ProfileAction.download, () async {
      final saved = await model.files.save(
        fileName: secretKeyFileName,
        bytes: Uint8List.fromList(
          utf8.encode(encodeSecretKeyFile(base64.decode(encoded))),
        ),
        dialogTitle: localized(language, 'Сохранить ключ', 'Save the key'),
      );
      if (saved) {
        _showFeedback(
          localized(language, 'Ключ сохранён.', 'Key saved.'),
          ok: true,
        );
      }
    });
  }

  Future<void> _run(_ProfileAction action, Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _pending = action;
      _feedback = null;
    });
    try {
      await work();
    } catch (error) {
      if (!mounted) return;
      final language = AppScope.of(context).vault.language;
      final raw = '$error';
      final text = action == _ProfileAction.download
          ? localized(
              language,
              'Не удалось сохранить файл ключа.',
              'The key file could not be saved.',
            )
          : describeFailure(raw, language);
      _showFeedback(
        text,
        ok: false,
        detail: raw == text || LocalFailure.read(raw) != null ? null : raw,
      );
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  void _showFeedback(String text, {required bool ok, String? detail}) {
    final action = _pending;
    if (mounted && action != null) {
      setState(
        () => _feedback = (action: action, text: text, ok: ok, detail: detail),
      );
    }
  }
}
