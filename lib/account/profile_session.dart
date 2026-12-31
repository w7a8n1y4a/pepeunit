part of '../app_model.dart';

class SyncReport {
  const SyncReport(this.reached, this.problems);

  final int reached;
  final List<String> problems;

  bool get empty => reached == 0 && problems.isEmpty;
}

enum _ProfileTransfer { send, receive, settings }

/// One transfer keeps the values from before its first asynchronous operation.
class _ProfileSync {
  _ProfileSync(Vault vault, {this.atSignIn = false})
    : login = vault.login,
      language = vault.language,
      timeZone = vault.timeZone,
      font = vault.font,
      icon = vault.iconPng,
      alerts = vault.alerts;

  final bool atSignIn;
  final String login;
  final String language;
  final String timeZone;
  final String font;
  final String? icon;
  final AlertPrefs alerts;
  bool started = false;
  bool languageEdited = false;
  bool timeZoneEdited = false;
  bool fontEdited = false;
}

mixin _ProfileSession on _SessionState {
  _ProfileSync? _profileSync;
  String? profileLoadFailure;
  bool get profileLoading => _profileSync?.atSignIn == true && target != null;

  /// Time left before the profile can be sent again.
  Duration get profileCooldownLeft =>
      _windowLeft(vault.profileSentAt, AppModel.profileCooldown);

  /// Time left before another account can be registered.
  Duration get registrationCooldownLeft =>
      _windowLeft(vault.registeredAt, AppModel.registrationCooldown);

  bool get canSendProfile =>
      vault.target != null && profileCooldownLeft == Duration.zero;

  bool get legacyProfile =>
      portraitOf(target?.url ?? '')?.version.startsWith('1.6.') == true;

  /// Starts the registration wait at the moment the cell is pressed.
  ///
  /// Sign out does not clear it, so the registration cell stays inactive
  /// while the new account is still signed in and after a quick sign-out.
  Future<void> holdRegistration() {
    vault.registeredAt = DateTime.now().millisecondsSinceEpoch;
    return _commit();
  }

  Future<void> setLogin(String login) {
    if (vault.login == login) return _pending;
    vault.login = login;
    return _commit();
  }

  Future<void> setIcon(Uint8List? png) {
    vault.iconPng = png == null || png.isEmpty ? null : base64.encode(png);
    return _commit();
  }

  Future<void> setLanguage(String code) {
    if (!knownLanguage(code) || vault.language == code) {
      return Future<void>.value();
    }
    _profileSync?.languageEdited = true;
    vault.language = code;
    return _commit();
  }

  Future<void> setLibraryRaw(bool value) {
    if (vault.libraryRaw == value) return Future<void>.value();
    vault.libraryRaw = value;
    return _commit();
  }

  Future<void> setTimeZone(int minutes) {
    if (!knownTimeZone(minutes)) return Future<void>.value();
    final stored = minutes.toString();
    if (vault.timeZone == stored) return Future<void>.value();
    _profileSync?.timeZoneEdited = true;
    vault.timeZone = stored;
    return _commit();
  }

  Future<void> setBillingUnit(CurrencyUnit unit) {
    if (vault.billingUnit == unit) return _pending;
    vault.billingUnit = unit;
    return _commit();
  }

  Future<void> setFont(String code) {
    if (!appFonts.containsKey(code) || vault.font == code) {
      return Future<void>.value();
    }
    _profileSync?.fontEdited = true;
    vault.font = code;
    return _commit();
  }

  Future<void> setScheduledAlerts(bool value) {
    if (vault.alerts.scheduled == value) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(scheduled: value);
    return _commit();
  }

  Future<void> setDataPipeAlerts(bool value) {
    if (vault.alerts.dataPipe == value) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(dataPipe: value);
    return _commit();
  }

  Future<void> setTelegramAlerts(bool value) {
    if (vault.alerts.telegram == value) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(telegram: value);
    return _commit();
  }

  Future<void> setAlertTime(String raw) {
    final time = canonicalAlertTime(raw);
    if (time == null || vault.alerts.time == time) return Future<void>.value();
    vault.alerts = vault.alerts.copyWith(time: time);
    return _commit();
  }

  /// One line of a sync report: the host, then what went wrong in words.
  String _problem(String host, Object error) =>
      '$host: ${describeFailure('$error', vault.language)}';

  // Registration and restored sessions already read the current user. Fill
  // only a missing avatar, keeping local settings and any edits made meanwhile.
  Future<void> _loadTargetIcons(
    InstanceRecord current,
    DirectoryUser? user,
    bool Function() active,
  ) async {
    final avatar = vault.iconPng == null ? user?.iconUuid : null;
    final token = current.token;
    await _loadPortraitIcon(current.url, active, avatar: avatar);
    if (avatar == null ||
        !active() ||
        !identical(current, target) ||
        current.token != token ||
        current.userUuid != user?.uuid ||
        vault.iconPng != null) {
      return;
    }
    final bytes = cachedIcon(avatar);
    if (bytes != null && pngSize(bytes) != null) await setIcon(bytes);
  }

  Future<void> _restoreProfile(
    _ProfileSync profile,
    InstanceRecord record,
    PepeunitApi client,
  ) async {
    final report = await _receiveProfile(record, client, profile);
    if (_disposed || !identical(_profileSync, profile)) return;
    _profileSync = null;
    profileLoadFailure = report.problems.isEmpty
        ? null
        : report.problems.join('\n');
    notifyListeners();
  }

  Future<SyncReport> saveProfileSettings(String login) async {
    if (!vault.hasKey || profileLoading) return const SyncReport(0, []);
    if (!loginStorable(login)) {
      throw const LocalFailure(
        'Проверьте логин в начале формы.',
        'Check the login at the top of the form.',
      );
    }
    final epoch = _targetEpoch;
    final current = target;
    await setLogin(login);
    if (!_activeEpoch(epoch) || !identical(current, target)) {
      return const SyncReport(0, []);
    }
    return _transferProfile(_ProfileTransfer.settings);
  }

  /// Pushes the local profile to the favorite instance at most once a minute.
  Future<SyncReport> broadcast() => _transferProfile(_ProfileTransfer.send);

  /// Copies the favorite instance's profile onto this device.
  Future<SyncReport> recall() => _transferProfile(_ProfileTransfer.receive);

  bool _activeProfile(
    _ProfileSync profile,
    InstanceRecord current,
    int epoch,
  ) =>
      _activeEpoch(epoch) &&
      identical(target, current) &&
      identical(_profileSync, profile);

  Future<SyncReport> _transferProfile(_ProfileTransfer action) async {
    if (!vault.hasKey) return const SyncReport(0, ['no-key']);
    final current = vault.target;
    final send = action == _ProfileTransfer.send;
    final receive = action == _ProfileTransfer.receive;
    if (current == null || (send && profileCooldownLeft != Duration.zero)) {
      return const SyncReport(0, []);
    }
    final profile = _profileSync = _ProfileSync(vault);
    final epoch = _targetEpoch;
    final url = current.url;
    final host = instanceHost(url);
    bool active() => _activeProfile(profile, current, epoch);
    try {
      if (send) {
        vault.profileSentAt = DateTime.now().millisecondsSinceEpoch;
        await _commit();
        if (!active()) return const SyncReport(0, []);
      } else if (receive) {
        profileLoadFailure = null;
      }
      final client = _clientFor(url);
      await _ensureTargetSession(current, client);
      if (!active()) return const SyncReport(0, []);
      if (receive) return await _receiveProfile(current, client, profile);

      final token = current.token!;
      final userUuid = current.userUuid!;
      final png = send ? iconBytes(profile.icon) : null;
      final legacy = legacyProfile;
      final minutes = int.tryParse(profile.timeZone);
      final problems = <String>[];
      Future<void> run(String section, Future<void> job) async {
        try {
          await job;
        } catch (error) {
          problems.add('$section — ${_problem(host, error)}');
        }
      }

      await Future.wait([
        if (png != null)
          run(
            localized(profile.language, 'Аватар', 'Avatar'),
            client.uploadIcon(token, userUuid, png),
          ),
        run(
          localized(profile.language, 'Профиль', 'Profile'),
          client.updateLogin(
            token,
            userUuid,
            profile.login,
            language: !legacy && knownLanguage(profile.language)
                ? profile.language
                : null,
            timeZone: !legacy && minutes != null && knownTimeZone(minutes)
                ? minutes
                : null,
            font: !legacy && appFonts.containsKey(profile.font)
                ? profile.font
                : null,
          ),
        ),
        run(
          localized(profile.language, 'Уведомления', 'Notifications'),
          client.updateNotificationSettings(token, profile.alerts.toPatch()),
        ),
      ]);
      if (!active()) return const SyncReport(0, []);
      await _commit();
      return SyncReport(problems.isEmpty ? 1 : 0, problems);
    } catch (error) {
      if (!active()) return const SyncReport(0, []);
      return SyncReport(0, [_problem(host, error)]);
    } finally {
      if (identical(_profileSync, profile)) _profileSync = null;
    }
  }

  /// Each field keeps any local edit made while the profile was in flight.
  Future<SyncReport> _receiveProfile(
    InstanceRecord record,
    PepeunitApi client,
    _ProfileSync profile,
  ) async {
    final epoch = _targetEpoch;
    final token = record.token!;
    final userUuid = record.userUuid!;
    final publicKey = vault.publicKey;
    final url = record.url;
    final host = instanceHost(url);
    bool active() =>
        _activeProfile(profile, record, epoch) &&
        vault.publicKey == publicKey &&
        record.token == token &&
        record.userUuid == userUuid;

    try {
      final user = await client.readDirectoryUser(token, userUuid);
      if (!active()) return const SyncReport(0, []);
      final problems = <String>[];
      Uint8List? png;
      AlertPrefs? alerts;
      final iconUuid = user.iconUuid;
      Future<void> pullIcon() async {
        if (iconUuid == null) return;
        try {
          final bytes = await _icons.load(
            origin: originOf(url),
            uuid: iconUuid,
            fetch: () => client.icon(token, iconUuid),
          );
          if (pngSize(bytes) == null) return;
          if (!profile.atSignIn) {
            png = bytes;
          } else if (active() && vault.iconPng == profile.icon) {
            vault.iconPng = base64.encode(bytes);
            await _commit();
          }
        } catch (error) {
          problems.add(_problem(host, error));
        }
      }

      Future<void> pullAlerts() async {
        try {
          alerts = AlertPrefs.fromPatch(
            await client.notificationSettings(token),
          );
        } catch (error) {
          problems.add(_problem(host, error));
        }
      }

      await Future.wait([pullIcon(), pullAlerts()]);
      if (!active()) return const SyncReport(0, []);
      if (user.login case final login? when vault.login == profile.login) {
        vault.login = login;
      }
      if (user.language case final language?
          when !profile.languageEdited && vault.language == profile.language) {
        vault.language = language;
      }
      if (user.timeZone case final minutes?
          when !profile.timeZoneEdited && vault.timeZone == profile.timeZone) {
        vault.timeZone = minutes.toString();
      }
      if (user.font case final font?
          when !profile.fontEdited && vault.font == profile.font) {
        vault.font = font;
      }
      final savedPng = png;
      if (savedPng != null && vault.iconPng == profile.icon) {
        vault.iconPng = base64.encode(savedPng);
      }
      final savedAlerts = alerts;
      if (savedAlerts != null && vault.alerts == profile.alerts) {
        vault.alerts = savedAlerts;
      }
      await _commit();
      return SyncReport(problems.isEmpty ? 1 : 0, problems);
    } catch (error) {
      if (!active()) return const SyncReport(0, []);
      return SyncReport(0, [_problem(host, error)]);
    }
  }
}

Duration _windowLeft(int? stamp, Duration window) {
  if (stamp == null) return Duration.zero;
  final elapsed = DateTime.now().millisecondsSinceEpoch - stamp;
  final width = window.inMilliseconds;
  if (elapsed < 0 || elapsed >= width) return Duration.zero;
  return Duration(milliseconds: width - elapsed);
}
