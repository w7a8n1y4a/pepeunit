import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/alerts.dart';
import 'package:pepeunit_client/account/icon_file.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/account/key_file_port.dart';
import 'package:pepeunit_client/account/key_mark.dart';
import 'package:pepeunit_client/account/login_name.dart';
import 'package:pepeunit_client/account/secret_key_file.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/file_drop.dart';
import 'package:pepeunit_client/instances/directory_user.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/locale/fonts.dart';
import 'package:pepeunit_client/locale/languages.dart';
import 'package:pepeunit_client/locale/time_zones.dart';
import 'package:pepeunit_client/features/workspace/workspace_select.dart';
import 'package:pepeunit_client/features/workspace/detail_layout.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_switch.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/features/account/account_profile_page.dart';
import 'package:pepeunit_client/features/account/profile_preferences.dart';

import 'support/avatar.dart';

const _favorite = 'https://favorite.example.test$instancePath';
const _other = 'https://other.example.test$instancePath';

void main() {
  test('phrases fall back and languages stay a list', () {
    expect(appLanguages.map((item) => item.code), ['ru', 'en']);
    expect(phrase('en', {'ru': 'Назад', 'en': 'Back'}), 'Back');
    expect(phrase('de', {'ru': 'Назад', 'en': 'Back'}), 'Назад');
    expect(knownLanguage('ru'), isTrue);
    expect(knownLanguage('de'), isFalse);
  });

  test('login keeps the allowed alphabet and length', () {
    expect(loginValid('ab'), isFalse);
    expect(loginValid('abc'), isFalse);
    expect(loginValid('pepe'), isTrue);
    expect(loginValid('A_z-9.0'), isTrue);
    expect(loginValid('a' * 20), isTrue);
    expect(loginValid('a' * 21), isFalse);
    expect(loginValid('bad login'), isFalse);
    expect(loginStorable(''), isTrue);
    expect(cleanLogin('pépé! '), 'pp');
    expect(cleanLogin('a' * 30).length, loginMax);
  });

  test('key mark is the backend hash, trimmed', () {
    final identity = Identity(
      publicKey: Uint8List.fromList(const [9, 8, 7, 6]),
      secretKey: Uint8List.fromList(const [1]),
    );
    final hex = identity.hashPublicKey;
    expect(hex, publicKeyHashHex(identity.publicKey));
    expect(
      keyMark(identity.publicKey),
      '${hex.substring(0, 6)}-${hex.substring(hex.length - 6)}',
    );
    expect(
      keyMarkFromBase64(identity.publicKeyBase64),
      keyMark(identity.publicKey),
    );
    expect(keyMarkFromBase64('%%%'), isNull);
  });

  test('the stored avatar must be a 192 PNG up to 128 KiB', () {
    expect(iconProblem(Uint8List(0)), 'empty');
    expect(iconProblem(Uint8List.fromList(const [1, 2, 3])), 'png');
    expect(iconProblem(_png(1, 1)), 'size');
    expect(iconProblem(_png(192, 192)), isNull);
    final heavy = Uint8List(iconMaxBytes + 1);
    heavy.setRange(0, 8, const [137, 80, 78, 71, 13, 10, 26, 10]);
    expect(iconProblem(heavy), 'large');
  });

  test('time zones use one city and a fixed offset', () {
    expect(formatUtcOffset(180), '+3');
    expect(formatUtcOffset(-300), '-5');
    expect(formatUtcOffset(330), '+5:30');
    expect(formatUtcOffset(0), '+0');
    expect(zoneLabel('UTC', 'ru'), 'Лондон +0');
    expect(zoneLabel('180', 'ru'), 'Гиперборея +3');
    expect(zoneLabel('180', 'en'), 'Hyperborea +3');
    expect(stepZone('0', 1), 60);
    expect(stepZone('0', -1), -60);
    expect(stepZone('840', 1), timeZones.first.minutes);
    final minutes = timeZones.map((zone) => zone.minutes).toList();
    expect(minutes.toSet().length, minutes.length);
  });

  test('stored UTC and an unknown language are normalized', () {
    final vault = Vault.fromJson({'timeZone': 'UTC', 'language': 'de'});
    expect(vault.timeZone, '0');
    expect(vault.language, 'ru');
    expect(Vault.fresh().language, 'ru');
    expect(Vault.fresh().timeZone, '0');
  });

  test('stored fonts survive reload and invalid codes fall back to Type B', () {
    expect(Vault.fresh().font, 'gost_type_b');
    expect(Vault.fromJson({}).font, defaultFont);
    for (final value in [null, '', true, 4, 'missing']) {
      expect(Vault.fromJson({'font': value}).font, defaultFont);
    }
    for (final code in appFonts.keys) {
      final vault = Vault(font: code);
      expect(Vault.decode(vault.copy().encode()).font, code);
    }
  });

  test('alert time stays HH:MM and round-trips with the account', () {
    expect(canonicalAlertTime('16:00'), '16:00');
    expect(canonicalAlertTime('16:00:00'), isNull);
    expect(canonicalAlertTime('25:00'), isNull);
    expect(stepAlertHour('00:10', -1), '23:10');
    expect(stepAlertHour('23:10', 1), '00:10');
    expect(stepAlertMinute('07:00', -1), '07:59');
    expect(stepAlertMinute('07:59', 1), '07:00');
    expect(cooldownClock(const Duration(milliseconds: 1)), '0:01');
    expect(cooldownClock(const Duration(seconds: 60)), '1:00');
    final vault = Vault.fromJson({
      'alerts': {'scheduled': false, 'time': 'bad', 'dataPipe': false},
    });
    expect(vault.alerts.scheduled, isFalse);
    expect(vault.alerts.time, AlertPrefs.defaultTime);
    expect(vault.alerts.dataPipe, isFalse);
    expect(vault.alerts.telegram, isTrue);
    final restored = Vault.decode(vault.encode());
    expect(restored.alerts.scheduled, isFalse);
    expect(restored.alerts.dataPipe, isFalse);
    expect(restored.alerts.telegram, isTrue);
    expect(restored.alerts.time, AlertPrefs.defaultTime);
  });

  test('registration and saved sessions fill only a missing avatar', () async {
    const origin = 'http://192.0.2.1:8080';
    final png = _png(192, 192);
    final store = MemoryVaultStore()
      ..vault.timeZone = '180'
      ..vault.font = 'fira_code';
    final requests = <http.Request>[];
    final token = 'h.${base64Url.encode(utf8.encode('{"uuid":"user"}'))}.s';
    var registered = false;
    AppModel client() => AppModel(
      store: store,
      hostedUrl: () async => origin,
      iconDisk: () async => null,
      client: MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path == '$apiV1Path/users') registered = true;
        if (path == '$apiV1Path/auth/challenge' && !registered) {
          return http.Response('{"error_code":933100}', 422);
        }
        if (path == '$apiV1Path/icons/avatar') {
          return http.Response.bytes(png, 200);
        }
        final data = switch (path) {
          '$apiV1Path/auth/challenge' => {'challenge': 'challenge'},
          '$apiV1Path/auth/token' => {'token': token},
          '$apiV1Path/users/user' => {
            'uuid': 'user',
            'role': 'Owner',
            'icon_uuid': 'avatar',
            'language': 'en',
            'time_zone': 0,
            'font': 'inter',
            'login': 'remote',
          },
          instancePath => {'version': '1.7.0', 'image_bin': 'AQID'},
          '$apiV1Path/peers' => {'peers': [], 'total_count': 0},
          _ => <String, Object?>{},
        };
        return http.Response(jsonEncode(data), 200);
      }),
    );
    await http.runWithClient(() async {
      for (final first in [true, false]) {
        requests.clear();
        store.vault.iconPng = null;
        final model = client();
        addTearDown(model.dispose);
        await model.load();
        if (first) await model.adoptIdentity(Identity.generate());
        expect(model.networkFailure, isNull);
        expect(model.target?.ownsInstance, isTrue);
        expect(model.vault.iconPng, base64.encode(png));
        expect(store.vault.iconPng, model.vault.iconPng);
        expect(store.vault.login, isEmpty);
        expect(store.vault.language, 'ru');
        expect(store.vault.timeZone, '180');
        expect(store.vault.font, 'fira_code');
        final paths = requests.map((r) => r.url.path);
        expect(paths.contains('$apiV1Path/users'), first);
        expect(paths.where((p) => p == '$apiV1Path/users/user'), hasLength(1));
        expect(paths, isNot(contains('$apiV1Path/notifications/settings')));
        final icon = requests.singleWhere(
          (r) => r.url.path == '$apiV1Path/icons/avatar',
        );
        expect(icon.url.origin, origin);
        expect(icon.headers['x-auth-token'], token);
      }
    }, () => MockClient((_) async => http.Response('', 403)));
  });

  for (final signOut in [false, true]) {
    final action = signOut ? 'sign-out' : 'a local edit';
    test('a late avatar download is ignored after $action', () async {
      final api = _PendingAvatarApi();
      final store = MemoryVaultStore();
      final model = AppModel(
        store: store,
        hostedUrl: () async => null,
        iconDisk: () async => null,
        api: (_) => api,
      );
      addTearDown(model.dispose);
      await model.load();
      await model.adoptIdentity(Identity.generate());
      final selecting = model.selectTarget(_favorite);
      await api.started.future.timeout(const Duration(seconds: 5));
      final local = _png(192, 192);
      if (signOut) {
        await model.signOut();
      } else {
        await model.setIcon(local);
      }
      api.download.complete(_png(64, 64));
      await selecting;
      expect(model.vault.iconPng, signOut ? isNull : base64.encode(local));
      expect(store.vault.iconPng, model.vault.iconPng);
    });
  }

  test('profile send hits the favorite once, then waits a minute', () async {
    final api = _ProfileApi();
    final origins = <String>[];
    final store = MemoryVaultStore();
    final model = AppModel(
      store: store,
      api: (origin) {
        origins.add(origin);
        return api;
      },
      hostedUrl: () async => null,
    );
    await model.load();
    expect(origins, isEmpty);
    await model.adoptIdentity(Identity.generate());
    model.vault.login = 'pepe';
    await model.setLanguage('en');
    expect((await store.read()).language, 'en');
    expect(api.preferences, isEmpty);
    await model.setTimeZone(-570);
    await model.setFont('open_sans');
    await model.setFont('unsupported');
    model.vault.iconPng = base64.encode(Uint8List.fromList(const [1, 2, 3]));
    model.vault.alerts = const AlertPrefs(scheduled: false, time: '07:30');
    model.vault.instances.add(
      InstanceRecord(url: 'https://unit.pepeunit.com', active: true),
    );
    model.vault.instances.add(
      InstanceRecord(url: 'https://other.pepeunit.com'),
    );

    final report = await model.broadcast();
    expect(report.problems, isEmpty);
    expect(report.reached, 1);
    expect(origins, ['https://unit.pepeunit.com']);
    expect(api.logins, ['pepe']);
    expect(api.preferences.single, (
      language: 'en',
      timeZone: -570,
      font: 'open_sans',
    ));
    expect(api.icons, [3]);
    expect(api.alerts.single, {
      'is_scheduled_alert_enable': false,
      'scheduled_notification_time': '07:30',
      'is_data_pipe_alert_enable': true,
      'is_telegram_alert_enable': true,
    });
    expect(model.canSendProfile, isFalse);
    expect((await store.read()).profileSentAt, isNotNull);

    final again = await model.broadcast();
    expect(again.empty, isTrue);
    expect(api.logins, ['pepe']);
    expect(origins, ['https://unit.pepeunit.com']);

    model.vault.profileSentAt =
        DateTime.now().millisecondsSinceEpoch -
        const Duration(seconds: 61).inMilliseconds;
    for (final instance in model.vault.instances) {
      instance.active = false;
    }
    final idle = await model.broadcast();
    expect(idle.empty, isTrue);
    expect(api.logins, ['pepe']);
    expect(model.canSendProfile, isFalse);
  });

  test('settings save all fields without re-uploading the avatar or using the manual cooldown', () async {
    final api = _ProfileApi();
    final store = MemoryVaultStore();
    final origins = <String>[];
    final model = AppModel(
      store: store,
      api: (origin) {
        origins.add(origin);
        return api;
      },
    );
    addTearDown(model.dispose);
    await model.adoptIdentity(Identity.generate());
    model.vault.instances.addAll([
      InstanceRecord(url: _other),
      InstanceRecord(url: _favorite, active: true),
    ]);
    await model.setIcon(_png(192, 192));
    expect((await model.broadcast()).reached, 1);
    expect(model.canSendProfile, isFalse);
    final sentAt = model.vault.profileSentAt;
    await model.setLanguage('en');
    await model.setTimeZone(345);
    await model.setFont('inter');
    await model.setAlertTime('05:15');
    await model.setTelegramAlerts(false);
    await model.setDataPipeAlerts(false);
    await model.setScheduledAlerts(false);
    expect((await model.saveProfileSettings('pepe')).reached, 1);
    final saved = await store.read();
    expect(saved.login, 'pepe');
    expect(saved.language, 'en');
    expect(saved.timeZone, '345');
    expect(saved.font, 'inter');
    expect(saved.alerts.time, '05:15');
    expect(saved.profileSentAt, sentAt);
    expect(api.icons, hasLength(1));
    expect(api.preferences.last, (
      language: 'en',
      timeZone: 345,
      font: 'inter',
    ));
    expect(
      api.alerts.last,
      const AlertPrefs(
        scheduled: false,
        time: '05:15',
        dataPipe: false,
        telegram: false,
      ).toPatch(),
    );
    await model.setTimeZone(-570);
    expect((await model.saveProfileSettings('pepe')).reached, 1);
    expect(api.preferences.last, (
      language: 'en',
      timeZone: -570,
      font: 'inter',
    ));
    expect((await model.saveProfileSettings('')).reached, 1);
    expect(api.logins.last, '');
    expect(origins.toSet(), {originOf(_favorite)});
    expect((await store.read()).login, '');
  });

  test('saving settings cannot send to a newly selected favorite', () async {
    final api = _ProfileApi();
    final store = MemoryVaultStore();
    final model = AppModel(store: store, api: (_) => api);
    addTearDown(model.dispose);
    await model.adoptIdentity(Identity.generate());
    final first = InstanceRecord(url: _favorite, active: true);
    final second = InstanceRecord(url: _other);
    model.vault.instances.addAll([first, second]);
    final saving = model.saveProfileSettings('pepe');
    first.active = false;
    second.active = true;
    expect((await saving).empty, isTrue);
    expect((await store.read()).login, 'pepe');
    expect(api.logins, isEmpty);
    expect(api.alerts, isEmpty);
  });

  test('profile sync keeps the login-only patch on 1.6', () async {
    final api = _LoginProfileApi();
    final model = AppModel(
      store: MemoryVaultStore(),
      api: (_) => api,
      hostedUrl: () async => _favorite,
    );
    addTearDown(model.dispose);
    await model.load();
    await model.adoptIdentity(Identity.generate());
    await model.setLogin('local');
    await model.setLanguage('en');
    await model.setTimeZone(345);
    await model.setFont('roboto');
    expect((await model.broadcast()).reached, 1);
    expect(api.logins.single, 'local');
    expect(api.preferences.single, (
      language: null,
      timeZone: null,
      font: null,
    ));
    expect((await model.saveProfileSettings('new-login')).reached, 1);
    expect(api.logins.last, 'new-login');
    expect(api.preferences.last, (language: null, timeZone: null, font: null));
    expect((await model.recall()).reached, 1);
    expect(model.vault.login, 'kept');
    expect(model.vault.language, 'en');
    expect(model.vault.timeZone, '345');
    expect(model.vault.font, 'roboto');
  });

  test('profile send uses the values chosen before sign-in started', () async {
    final api = _LoginProfileApi()..challengeBarrier = Completer<void>();
    final model = AppModel(store: MemoryVaultStore(), api: (_) => api);
    addTearDown(model.dispose);
    await model.adoptIdentity(Identity.generate());
    model.vault.instances.add(InstanceRecord(url: _favorite, active: true));
    model.portraits[_favorite] = const InstancePortrait(
      url: _favorite,
      version: '1.7.0',
    );
    await model.setLogin('first');
    await model.setLanguage('en');
    await model.setTimeZone(345);
    await model.setFont('gost_type_a');
    final sending = model.broadcast();
    await api.challengeStarted.future.timeout(const Duration(seconds: 5));
    await model.setLogin('edited');
    await model.setLanguage('ru');
    await model.setTimeZone(180);
    await model.setFont('lato');
    api.challengeBarrier!.complete();
    expect((await sending).reached, 1);
    expect(api.logins.single, 'first');
    expect(api.preferences.single, (
      language: 'en',
      timeZone: 345,
      font: 'gost_type_a',
    ));
    expect(model.vault.login, 'edited');
    expect(model.vault.language, 'ru');
    expect(model.vault.timeZone, '180');
    expect(model.vault.font, 'lato');
  });

  test('profile pull keeps local values for missing fields', () async {
    final api = _ProfileApi();
    final store = MemoryVaultStore();
    final model = AppModel(
      store: store,
      api: (origin) => api,
      hostedUrl: () async => null,
    );
    await model.load();
    await model.adoptIdentity(Identity.generate());
    model.vault.login = 'local';
    model.vault.docsLanguage = 'ru';
    await model.setTimeZone(345);
    await model.setFont('inter');
    api.remoteLogin = null;
    model.vault.alerts = const AlertPrefs(scheduled: true, time: '16:00');
    model.vault.instances.add(
      InstanceRecord(url: 'https://unit.pepeunit.com', active: true),
    );

    final idle = await model.recall();
    expect(idle.empty, isFalse);
    expect(model.vault.login, 'local');
    expect(model.vault.language, 'ru');
    expect(model.vault.timeZone, '345');
    expect(model.vault.font, 'inter');

    final png = _png(64, 64);
    api.remoteLogin = 'remote';
    api.remoteLanguage = 'en';
    api.remoteTimeZone = 0;
    api.remoteFont = 'open_sans';
    api.remoteIcon = png;
    api.remoteAlerts = {
      'is_scheduled_alert_enable': false,
      'scheduled_notification_time': '09:15',
      'is_data_pipe_alert_enable': false,
      'is_telegram_alert_enable': true,
    };
    final report = await model.recall();
    expect(report.problems, isEmpty);
    expect(report.reached, 1);
    expect(model.vault.login, 'remote');
    expect(model.vault.iconPng, base64.encode(png));
    expect(model.vault.alerts.scheduled, isFalse);
    expect(model.vault.alerts.time, '09:15');
    expect(model.vault.alerts.dataPipe, isFalse);
    expect(model.vault.alerts.telegram, isTrue);
    expect((await store.read()).login, 'remote');
    expect((await store.read()).alerts.time, '09:15');
    expect((await store.read()).language, 'en');
    expect((await store.read()).timeZone, '0');
    expect((await store.read()).font, 'open_sans');
    expect((await store.read()).docsLanguage, 'ru');

    model.vault.instances.clear();
    final missing = await model.recall();
    expect(missing.empty, isTrue);
    expect(model.vault.login, 'remote');
  });

  testWidgets('key login opens the profile while the favorite loads', (
    tester,
  ) async {
    final png = _png(192, 192);
    final api = _LoginProfileApi()
      ..remoteLogin = 'stored-profile'
      ..remoteIcon = png
      ..remoteAlerts = {
        'is_scheduled_alert_enable': false,
        'scheduled_notification_time': '09:15',
        'is_data_pipe_alert_enable': false,
        'is_telegram_alert_enable': true,
      };
    final identity = Identity.generate();
    final files = MemoryKeyFilePort()
      ..nextPick = utf8.encode(encodeSecretKeyFile(identity.secretKey));
    final store = MemoryVaultStore();
    final model = AppModel(
      store: store,
      files: files,
      api: (_) => api,
      hostedUrl: () async => _favorite,
    );
    addTearDown(model.dispose);
    await model.load();
    api.profileBarrier = Completer<void>();
    api.peerUrlsBarrier = Completer<void>();
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Аккаунт'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Вход'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Загрузка ключа'));
    final overview = find.byKey(const ValueKey('profile-overview'));
    await _until(
      tester,
      () => overview.evaluate().isNotEmpty && api.profileStarted.isCompleted,
    );
    expect(model.vault.login, isEmpty);
    expect(model.profileLoading, isTrue);
    expect(model.signedIn, isTrue);

    api.profileBarrier!.complete();
    await _until(
      tester,
      () =>
          !model.profileLoading &&
          find.text('stored-profile').evaluate().isNotEmpty,
    );

    expect(api.profileReads, 1);
    expect(api.challenges, 1);
    expect(model.target?.url, _favorite);
    expect(model.networkBusy, isTrue);
    final saved = await store.read();
    expect(saved.login, 'stored-profile');
    expect(saved.iconPng, base64.encode(png));
    expect(saved.alerts.toPatch(), api.remoteAlerts);
    api.peerUrlsBarrier!.complete();
    await _until(tester, () => !model.networkBusy);
    expect(tester.takeException(), isNull);
  });

  test('refreshing during sign-in keeps the pending profile import', () async {
    final api = _LoginProfileApi()
      ..remoteLogin = 'stored-profile'
      ..remoteLanguage = 'en'
      ..remoteTimeZone = 765
      ..remoteFont = 'fira_code'
      ..challengeBarrier = Completer<void>();
    final model = AppModel(
      store: MemoryVaultStore(),
      api: (_) => api,
      hostedUrl: () async => _favorite,
    );
    addTearDown(model.dispose);
    await model.load();

    await model.adoptIdentity(Identity.generate(), loadProfile: true);
    await api.challengeStarted.future.timeout(const Duration(seconds: 5));
    final refresh = model.refreshTarget();
    await Future<void>.delayed(Duration.zero);
    expect(api.challenges, 1);

    api.challengeBarrier!.complete();
    await refresh;
    await _waitForProfile(model);

    expect(api.profileReads, 1);
    expect(model.vault.login, 'stored-profile');
    expect(model.vault.language, 'en');
    expect(model.vault.timeZone, '765');
    expect(model.vault.font, 'fira_code');
    expect(model.signedIn, isTrue);
    expect(model.profileLoadFailure, isNull);
  });

  test(
    'key sign-in loads the avatar when the first favorite is selected',
    () async {
      final png = _png(64, 64);
      final api = _LoginProfileApi()
        ..remoteIcon = png
        ..alertsBarrier = Completer<void>();
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        hostedUrl: () async => null,
      );
      addTearDown(model.dispose);
      await model.load();

      await model.adoptIdentity(Identity.generate(), loadProfile: true);

      expect(model.profileLoading, isFalse);
      expect(api.profileReads, 0);

      final avatarLoaded = Completer<void>();
      model.addListener(() {
        if (model.vault.iconPng != null && !avatarLoaded.isCompleted) {
          avatarLoaded.complete();
        }
      });
      await model.selectTarget(_favorite);
      await avatarLoaded.future.timeout(const Duration(seconds: 5));

      expect(model.target?.role, 'User');
      expect(api.profileReads, 1);
      expect(model.vault.iconPng, base64.encode(png));
      expect(model.profileLoading, isTrue);

      api.alertsBarrier!.complete();
      await _waitForProfile(model);
    },
  );

  test(
    'a failed profile restore does not prevent sign-in or manual retry',
    () async {
      final api = _LoginProfileApi()..profileError = StateError('unavailable');
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        hostedUrl: () async => _favorite,
      );
      addTearDown(model.dispose);
      await model.load();

      await model.adoptIdentity(Identity.generate(), loadProfile: true);
      await _waitForProfile(model);

      expect(api.profileReads, 1);
      expect(model.signedIn, isTrue);
      expect(model.vault.login, isEmpty);
      expect(model.profileLoadFailure, isNotNull);
      api.profileError = null;
      api.remoteLogin = 'available';
      final report = await model.recall();
      expect(report.problems, isEmpty);
      expect(report.reached, 1);
      expect(model.vault.login, 'available');
      expect(model.profileLoadFailure, isNull);
    },
  );

  test('key login without a favorite stays local', () async {
    final api = _LoginProfileApi();
    final store = MemoryVaultStore();
    final model = AppModel(
      store: store,
      api: (_) => api,
      hostedUrl: () async => null,
    );
    addTearDown(model.dispose);
    await model.load();

    await model.adoptIdentity(Identity.generate(), loadProfile: true);

    expect(api.challenges, 0);
    expect(api.profileReads, 0);
    expect(model.target, isNull);
    expect((await store.read()).hasKey, isTrue);
  });

  for (final automatic in [false, true]) {
    test('a pending ${automatic ? 'sign-in' : 'manual'} profile read '
        'preserves edits to individual preferences', () async {
      final api = _LoginProfileApi()
        ..remoteLogin = 'loaded'
        ..remoteLanguage = automatic ? 'en' : 'ru'
        ..remoteTimeZone = -570
        ..remoteFont = 'lato'
        ..profileBarrier = Completer<void>();
      final store = MemoryVaultStore();
      final model = AppModel(
        store: store,
        api: (_) => api,
        hostedUrl: () async => _favorite,
      );
      addTearDown(model.dispose);
      await model.load();
      await model.adoptIdentity(Identity.generate(), loadProfile: automatic);
      final manual = automatic ? null : model.recall();
      await api.profileStarted.future.timeout(const Duration(seconds: 5));
      await model.setLanguage('en');
      await model.setFont('inter');
      if (automatic) {
        await model.setLanguage('ru');
        await model.setTimeZone(765);
        await model.setFont(defaultFont);
      }
      api.profileBarrier!.complete();
      if (manual != null) {
        expect((await manual).reached, 1);
      } else {
        await _waitForProfile(model);
      }
      final saved = await store.read();
      expect(saved.login, 'loaded');
      expect(saved.language, automatic ? 'ru' : 'en');
      expect(saved.timeZone, automatic ? '765' : '-570');
      expect(saved.font, automatic ? defaultFont : 'inter');
    });
  }

  test('a late manual profile read cannot replace a newer read', () async {
    final barrier = Completer<void>();
    final api = _LoginProfileApi()..profileBarrier = barrier;
    final model = AppModel(
      store: MemoryVaultStore(),
      api: (_) => api,
      hostedUrl: () async => _favorite,
    );
    addTearDown(model.dispose);
    await model.load();
    await model.adoptIdentity(Identity.generate());
    final first = model.recall();
    await api.profileStarted.future.timeout(const Duration(seconds: 5));
    api.profileBarrier = null;
    expect((await model.recall()).reached, 1);
    api.remoteLanguage = 'en';
    api.remoteTimeZone = 210;
    barrier.complete();
    expect((await first).empty, isTrue);
    expect(model.vault.language, 'ru');
    expect(model.vault.timeZone, '0');
  });

  test(
    'a delayed font from an old key cannot replace the current profile',
    () async {
      final old = _LoginProfileApi()
        ..remoteFont = 'inter'
        ..profileBarrier = Completer<void>();
      final current = _LoginProfileApi()..remoteFont = 'open_sans';
      final store = MemoryVaultStore();
      var api = old;
      final model = AppModel(
        store: store,
        api: (_) => api,
        hostedUrl: () async => _favorite,
      );
      addTearDown(model.dispose);
      await model.load();
      await model.adoptIdentity(Identity.generate(), loadProfile: true);
      await old.profileStarted.future.timeout(const Duration(seconds: 5));
      api = current;
      await model.adoptIdentity(Identity.generate(), loadProfile: true);
      await _waitForProfile(model);
      expect(model.vault.font, 'open_sans');
      old.profileBarrier!.complete();
      await Future<void>.delayed(Duration.zero);
      expect((await store.read()).font, 'open_sans');
    },
  );

  for (final signOut in [true, false]) {
    test('a late profile cannot overwrite the vault after '
        '${signOut ? 'sign-out' : 'switching instances'}', () async {
      final old = _LoginProfileApi()
        ..remoteLogin = 'old-profile'
        ..remoteLanguage = 'en'
        ..remoteTimeZone = 330
        ..remoteFont = 'roboto'
        ..remoteIcon = _png(192, 192)
        ..remoteAlerts = {'scheduled_notification_time': '09:15'}
        ..profileBarrier = Completer<void>();
      final next = _LoginProfileApi();
      final store = MemoryVaultStore();
      final model = AppModel(
        store: store,
        api: (origin) => origin == originOf(_favorite) ? old : next,
        hostedUrl: () async => _favorite,
      );
      addTearDown(model.dispose);
      await model.load();
      await model.adoptIdentity(Identity.generate(), loadProfile: true);
      await old.profileStarted.future.timeout(const Duration(seconds: 5));

      if (signOut) {
        await model.signOut();
      } else {
        await model.selectTarget(_other);
        await model.setLogin('active-profile');
      }
      old.profileBarrier!.complete();
      await Future<void>.delayed(Duration.zero);

      final saved = await store.read();
      expect(saved.login, signOut ? '' : 'active-profile');
      expect(saved.language, 'ru');
      expect(saved.timeZone, '0');
      expect(saved.font, defaultFont);
      expect(saved.iconPng, isNull);
      expect(saved.alerts.toJson(), const AlertPrefs().toJson());
      expect(saved.target?.url, signOut ? _favorite : _other);
      expect(saved.hasKey, !signOut);
      if (signOut) expect(saved.target?.signedIn, isFalse);
    });
  }

  for (final (language, width) in [('ru', 350.0), ('en', 1120.0)]) {
    testWidgets('font selector previews and persists a choice in $language', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryVaultStore();
      final model = AppModel(store: store)..vault.language = language;
      addTearDown(model.dispose);
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: ProfileApplication()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find.byKey(const ValueKey('profile-font-preview'));
      expect(
        tester.widget<Text>(preview).style?.fontFamily,
        fontFamily(defaultFont),
      );
      final field = find.widgetWithText(
        WorkspaceSelect<String>,
        fontFamily(defaultFont),
      );
      final selector = tester.widget<WorkspaceSelect<String>>(field);
      expect(
        selector.label,
        language == 'ru' ? 'Шрифт интерфейса' : 'Interface font',
      );
      expect(selector.options.map((option) => option.value), appFonts.keys);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fira Code'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(preview).style?.fontFamily, 'Fira Code');
      expect((await store.read()).font, 'fira_code');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'one profile edits the account, notifications and app preferences',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final files = MemoryKeyFilePort();
      final store = MemoryVaultStore();
      final model = AppModel(
        store: store,
        files: files,
        api: (_) => _ProfileApi(),
        hostedUrl: () async => null,
      );
      await model.load();
      final publicKey = Uint8List.fromList(const [4, 5, 6, 7, 8]);
      await model.adoptIdentity(
        Identity(
          publicKey: publicKey,
          secretKey: Uint8List.fromList(const [9]),
        ),
      );
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Аккаунт'));
      await tester.pumpAndSettle();

      Future<void> tapVisible(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> select(Finder field, String label) async {
        await tapVisible(field);
        final option = find.text(label);
        if (option.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            option,
            90,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await tapVisible(option.last);
      }

      final profile = find.byType(AccountProfilePage);
      final avatar = find.byKey(const ValueKey('profile-avatar'));
      final login = find.byKey(const ValueKey('login-field'));
      final preferences = find.byType(ProfileApplication);
      final notifications = find.byType(ProfileNotifications);
      final save = find.widgetWithText(TextButton, 'Сохранить');

      expect(profile, findsOneWidget);
      expect(tester.getSize(avatar), const Size(192, 192));
      expect(find.text(keyMark(publicKey)), findsOneWidget);
      final portrait = find.byKey(const ValueKey('profile-portrait'));
      final frame = tester.getRect(portrait);
      final picture = tester.getRect(avatar);
      expect(picture.top - frame.top, picture.left - frame.left);
      expect(picture.top - frame.top, frame.right - picture.right);
      final overview = find.byKey(const ValueKey('profile-overview'));
      final navigation = find.byType(DetailNavigation);
      expect(
        tester
            .widgetList<DetailLink>(find.byType(DetailLink))
            .map((item) => item.label),
        ['Обзор', 'Настройки', 'Обмен профилем', 'Перенос аккаунта'],
      );
      final download = find.widgetWithText(CatalogButton, 'Скачать ключ');
      expect(tester.widget<CatalogButton>(download).primary, isTrue);
      expect(find.descendant(of: overview, matching: download), findsOneWidget);
      expect(
        tester.getCenter(download).dy,
        tester.getCenter(find.text('Логин не задан')).dy,
      );
      expect(frame.top, tester.getRect(overview).top);
      expect(frame.right, lessThan(tester.getRect(overview).left));
      expect(tester.getRect(navigation).top, greaterThan(frame.bottom));
      expect(login, findsNothing);
      expect(notifications, findsNothing);
      expect(preferences, findsNothing);
      for (final id in ['units', 'repos', 'links', 'dashboards']) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('profile-stat-$id')),
            matching: find.text('0'),
          ),
          findsOneWidget,
        );
      }
      final messenger = tester.binding.defaultBinaryMessenger;
      String? clipboard;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tapVisible(find.byKey(const ValueKey('profile-copy-hash')));
      expect(clipboard, publicKeyHashHex(publicKey));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1440, 560);
      await tester.pumpAndSettle();
      await _profileTab(tester, 'Перенос аккаунта');
      expect(find.text('Выбрать инстанс'), findsWidgets);
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpAndSettle();
      await _profileTab(tester, 'Обмен профилем');
      expect(find.byKey(const ValueKey('profile-transfer')), findsOneWidget);
      expect(download, findsNothing);
      final signOut = find.widgetWithText(CatalogButton, 'Выход');
      final back = find.byKey(const ValueKey('workspace-back'));
      expect(tester.widget<CatalogButton>(signOut).danger, isTrue);
      expect(
        tester.getRect(signOut).right,
        lessThan(tester.getRect(back).left),
      );
      expect(tester.getCenter(signOut).dy, tester.getCenter(back).dy);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Отправить'))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Загрузить'))
            .onPressed,
        isNull,
      );
      await _profileTab(tester, 'Настройки');
      expect(tester.getRect(portrait), frame);
      expect(login, findsOneWidget);

      await model.setLogin('remote');
      await tester.pump();
      expect(tester.widget<TextField>(login).controller!.text, 'remote');

      await tester.enterText(login, 'ab');
      await tester.pump();
      expect(find.textContaining('Введите 4–20 символов'), findsOneWidget);
      expect(model.vault.login, 'remote');
      expect(tester.widget<TextButton>(save).onPressed, isNull);

      await tester.enterText(login, 'pepe');
      await tester.pump();
      expect(model.vault.login, 'remote');
      expect((await store.read()).login, 'remote');
      await tapVisible(save);
      expect(model.vault.login, 'pepe');
      expect((await store.read()).login, 'pepe');
      expect(find.text('Настройки сохранены на устройстве.'), findsOneWidget);
      expect(
        tester.getRect(preferences).bottom,
        lessThan(tester.getRect(save).top),
      );

      await tester.enterText(login, 'pepe!');
      await tester.pump();
      expect(tester.widget<TextButton>(save).onPressed, isNull);
      await tapVisible(find.widgetWithText(TextButton, 'Сбросить'));
      expect(tester.widget<TextField>(login).controller!.text, 'pepe');

      expect(login, findsOneWidget);
      expect(notifications, findsOneWidget);
      expect(preferences, findsOneWidget);
      expect(
        tester.getRect(login).bottom,
        lessThan(tester.getRect(notifications).top),
      );
      expect(
        tester.getRect(notifications).bottom,
        lessThan(tester.getRect(preferences).top),
      );
      final zone = find.descendant(
        of: preferences,
        matching: find.byType(WorkspaceSelect<int>),
      );
      await select(zone, 'Лагос +1');
      expect((await store.read()).timeZone, '60');

      await tapVisible(
        find.widgetWithText(WorkspaceSwitch, 'Ежедневные сводки'),
      );
      expect((await store.read()).alerts.scheduled, isFalse);
      final hour = find
          .descendant(
            of: notifications,
            matching: find.byType(WorkspaceSelect<int>),
          )
          .first;
      await select(hour, '17');
      expect((await store.read()).alerts.time, '17:00');

      await select(
        find.widgetWithText(WorkspaceSelect<String>, 'Русский'),
        'English',
      );
      expect((await store.read()).language, 'en');
      expect(tester.widget<WorkspaceSelect<int>>(zone).value, 60);
      expect(find.text('Lagos +1').hitTestable(), findsOneWidget);
      expect(profile, findsOneWidget);

      files.nextPick = Uint8List.fromList(const [1, 2, 3]);
      await tapVisible(avatar);
      expect(find.textContaining('Cannot open the image.'), findsOneWidget);

      final tooSmall = find.textContaining('Choose an image at least 192');
      files.nextPick = _png(192, 191);
      await tapVisible(avatar);
      expect(tooSmall, findsOneWidget);
      expect(avatarCropFrame, findsNothing);
      expect(model.vault.iconPng, isNull);

      files.nextPick = base64Decode(jpegAvatar);
      await tester.tap(avatar);
      await waitForAvatar(tester, () => model.vault.iconPng != null);
      expect(avatarCropFrame, findsNothing);
      expect(iconProblem(base64Decode(model.vault.iconPng!)), isNull);
      expect(tooSmall, findsNothing);
      final firstAvatar = model.vault.iconPng;

      files.nextPick = _png(384, 384);
      await tester.tap(avatar);
      await waitForAvatarCrop(tester);
      expect(model.vault.iconPng, firstAvatar);
      await tester.tap(avatarCropCancel);
      await tester.pumpAndSettle();
      expect(avatarCropFrame, findsNothing);
      expect((await store.read()).iconPng, firstAvatar);

      void dropAvatar(Uint8List bytes, String name) {
        final drop = find.ancestor(of: avatar, matching: find.byType(FileDrop));
        tester
            .widget<FileDrop>(drop)
            .onDrop(
              DropDoneDetails(
                files: [DropItemFile.fromData(bytes, name: name)],
                localPosition: Offset.zero,
                globalPosition: Offset.zero,
              ),
            );
      }

      dropAvatar(_png(191, 300), 'small.png');
      await tester.pumpAndSettle();
      expect(tooSmall, findsOneWidget);
      expect(avatarCropFrame, findsNothing);
      expect(model.vault.iconPng, firstAvatar);

      dropAvatar(base64Decode(wideWebpAvatar), 'wide.webp');
      await waitForAvatarCrop(tester);
      expect(model.vault.iconPng, firstAvatar);
      await tester.tap(avatarCropApply);
      await waitForAvatar(tester, () => model.vault.iconPng != firstAvatar);
      expect(avatarCropFrame, findsNothing);
      expect(tooSmall, findsNothing);
      expect(iconProblem(base64Decode((await store.read()).iconPng!)), isNull);
      expect(
        find.descendant(of: avatar, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(profile, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'settings save to the favorite before a separate full profile exchange',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final platform = tester.binding.platformDispatcher;
      platform.defaultRouteNameTestValue = '/people';
      addTearDown(platform.clearDefaultRouteNameTestValue);
      final api = _ProfileApi();
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        hostedUrl: () async => null,
      );
      await model.load();
      await model.adoptIdentity(Identity.generate());
      model.vault.instances.add(
        InstanceRecord(url: 'https://unit.pepeunit.com', active: true),
      );
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();

      final login = find.byKey(const ValueKey('login-field'));
      final send = find.widgetWithText(TextButton, 'Отправить');
      final pull = find.widgetWithText(TextButton, 'Загрузить');
      await _profileTab(tester, 'Настройки');
      await tester.enterText(login, 'saved-login');
      await _profileTab(tester, 'Обмен профилем');
      expect(find.text('unit.pepeunit.com'), findsWidgets);
      expect(tester.widget<TextButton>(send).onPressed, isNull);
      expect(tester.widget<TextButton>(pull).onPressed, isNull);
      await _profileTab(tester, 'Настройки');
      expect(tester.widget<TextField>(login).controller!.text, 'saved-login');
      final save = find.byKey(const ValueKey('profile-save'));
      Future<void> saveSettings() async {
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
      }

      await saveSettings();
      expect(api.logins, ['saved-login']);
      expect(api.preferences.single, (
        language: 'ru',
        timeZone: 0,
        font: defaultFont,
      ));
      expect(api.alerts.single, const AlertPrefs().toPatch());
      expect(
        find.text('Настройки сохранены на устройстве и на unit.pepeunit.com.'),
        findsOneWidget,
      );
      expect(tester.widget<CatalogButton>(save).onPressed, isNull);
      final font = find.widgetWithText(
        WorkspaceSelect<String>,
        fontFamily(defaultFont),
      );
      await tester.ensureVisible(font);
      await tester.pumpAndSettle();
      await tester.tap(font);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lato'));
      await tester.pumpAndSettle();
      expect(tester.widget<CatalogButton>(save).onPressed, isNotNull);
      expect(api.preferences, hasLength(1));
      final toggle = find.widgetWithText(WorkspaceSwitch, 'DataPipe');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(api.alerts, hasLength(1));
      expect(tester.widget<CatalogButton>(save).onPressed, isNotNull);
      api.alertsError = ApiException(503, 'unavailable');
      await saveSettings();
      expect(find.textContaining('На устройстве сохранено.'), findsOneWidget);
      expect(
        find.textContaining('Уведомления — unit.pepeunit.com'),
        findsOneWidget,
      );
      expect(tester.widget<CatalogButton>(save).onPressed, isNotNull);
      api.alertsError = null;
      await saveSettings();
      expect(api.alerts.last['is_data_pipe_alert_enable'], isFalse);
      expect(api.preferences.last.font, 'lato');
      expect(api.logins, hasLength(3));
      expect(api.icons, isEmpty);
      await _profileTab(tester, 'Обмен профилем');
      expect(tester.widget<TextButton>(send).onPressed, isNotNull);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(api.logins, hasLength(4));
      expect(tester.widget<TextButton>(send).onPressed, isNull);

      api.remoteLogin = 'remote-login';
      api.remoteLanguage = 'en';
      api.remoteTimeZone = 345;
      api.remoteFont = 'gost_type_a';
      await tester.tap(pull);
      await tester.pumpAndSettle();
      expect(
        find.text('Profile loaded from unit.pepeunit.com.'),
        findsOneWidget,
      );
      await _profileTab(tester, 'Settings');
      expect(find.text('Kathmandu +5:45'), findsOneWidget);
      expect(find.text('OpenGost Type A'), findsOneWidget);
      expect(tester.widget<TextField>(login).controller!.text, 'remote-login');
      expect(model.vault.login, 'remote-login');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the old notification address reveals the same profile on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final platform = tester.binding.platformDispatcher;
      platform.defaultRouteNameTestValue = '/people/settings/alerts';
      addTearDown(platform.clearDefaultRouteNameTestValue);
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => _ProfileApi(),
        hostedUrl: () async => null,
      );
      await model.load();
      await model.adoptIdentity(Identity.generate());
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AccountProfilePage), findsOneWidget);
      expect(
        find.widgetWithText(WorkspaceSwitch, 'Ежедневные сводки').hitTestable(),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('profile-avatar')), findsNothing);
      final selector = find.byKey(const ValueKey('profile-sections'));
      expect(selector, findsOneWidget);
      expect(find.byType(ProfileApplication), findsOneWidget);
      expect(find.byType(ProfileNotifications), findsOneWidget);
      expect(find.byKey(const ValueKey('login-field')), findsOneWidget);
      await tester.tap(
        find.widgetWithText(WorkspaceSwitch, 'Ежедневные сводки'),
      );
      await tester.pumpAndSettle();
      final save = find.byKey(const ValueKey('profile-save'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(tester.widget<CatalogButton>(save).fullWidth, isTrue);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Настройки сохранены на устройстве.'), findsOneWidget);
      expect(model.vault.alerts.scheduled, isFalse);
      await tester.ensureVisible(selector);
      await tester.pumpAndSettle();
      await tester.tap(selector);
      await tester.pumpAndSettle();
      expect(find.text('Мониторинг'), findsNothing);
      await tester.tap(find.text('Обмен профилем').last);
      await tester.pumpAndSettle();
      expect(find.byType(ProfileApplication), findsNothing);
      expect(find.byType(ProfileNotifications), findsNothing);
      expect(
        tester.getRect(find.text('Отправить')).bottom,
        lessThan(tester.getRect(find.text('Загрузить')).top),
      );
      final workspace = tester.element(find.byType(AccountProfilePage).first);
      GoRouter.of(workspace).go('/people');
      await tester.pumpAndSettle();
      final title = find.text('Профиль');
      final back = find.byKey(const ValueKey('workspace-back'));
      final download = find.bySemanticsLabel('Скачать ключ');
      final signOut = find.bySemanticsLabel('Выход');
      expect(tester.getCenter(title).dy, tester.getCenter(back).dy);
      expect(
        tester.getRect(download).top,
        greaterThan(
          tester
              .getRect(find.byKey(const ValueKey('profile-copy-hash')))
              .bottom,
        ),
      );
      expect(tester.getCenter(signOut).dy, tester.getCenter(back).dy);
      final portrait = tester.getRect(
        find.byKey(const ValueKey('profile-portrait')),
      );
      final overview = tester.getRect(
        find.byKey(const ValueKey('profile-overview')),
      );
      expect(portrait.bottom, lessThan(overview.top));
      expect(find.byType(ProfileApplication), findsNothing);
      expect(find.byType(ProfileNotifications), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _profileTab(WidgetTester tester, String label) async {
  final link = find.widgetWithText(DetailLink, label);
  await tester.ensureVisible(link);
  await tester.pumpAndSettle();
  await tester.tap(link);
  await tester.pumpAndSettle();
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 50; i++) {
    if (ready()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  fail('timed out');
}

Future<void> _waitForProfile(AppModel model) async {
  if (!model.profileLoading) return;
  final ready = Completer<void>();
  void check() {
    if (!model.profileLoading && !ready.isCompleted) ready.complete();
  }

  model.addListener(check);
  try {
    await ready.future.timeout(const Duration(seconds: 5));
  } finally {
    model.removeListener(check);
  }
}

Uint8List _png(int width, int height) {
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0);
    for (var x = 0; x < width; x++) {
      raw.addByte(220);
      raw.addByte(30);
      raw.addByte(30);
    }
  }
  final out = BytesBuilder();
  out.add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  final header = ByteData(13);
  header.setUint32(0, width);
  header.setUint32(4, height);
  header.setUint8(8, 8);
  header.setUint8(9, 2);
  out.add(_chunk('IHDR', header.buffer.asUint8List()));
  out.add(_chunk('IDAT', Uint8List.fromList(zlib.encode(raw.takeBytes()))));
  out.add(_chunk('IEND', Uint8List(0)));
  return out.takeBytes();
}

Uint8List _chunk(String type, Uint8List data) {
  final typeBytes = ascii.encode(type);
  final crc = ByteData(4)..setUint32(0, _crc32([...typeBytes, ...data]));
  final length = ByteData(4)..setUint32(0, data.length);
  return Uint8List.fromList([
    ...length.buffer.asUint8List(),
    ...typeBytes,
    ...data,
    ...crc.buffer.asUint8List(),
  ]);
}

class _ProfileApi extends PepeunitApi {
  _ProfileApi() : super('https://example.test');

  final logins = <String>[];
  final preferences = <({String? language, int? timeZone, String? font})>[];
  final icons = <int>[];
  final alerts = <Map<String, Object?>>[];
  Object? alertsError;
  String? remoteLogin = 'kept';
  String? remoteLanguage;
  int? remoteTimeZone;
  String? remoteFont;
  Uint8List? remoteIcon;
  Map<String, Object?> remoteAlerts = {
    'is_scheduled_alert_enable': true,
    'scheduled_notification_time': '16:00',
    'is_data_pipe_alert_enable': true,
    'is_telegram_alert_enable': true,
  };

  @override
  Future<String> challenge(String hashPublicKey) async => 'challenge';

  @override
  Future<String> auth(String challengeToken, String signatureBase64) async {
    final payload = base64Url.encode(utf8.encode('{"uuid":"user-1"}'));
    return 'h.$payload.s';
  }

  @override
  Future<DirectoryUser> user(String token, String uuid) async =>
      DirectoryUser.fromJson({'role': 'User', 'uuid': uuid});

  @override
  Future<void> updateLogin(
    String token,
    String userUuid,
    String login, {
    String? language,
    int? timeZone,
    String? font,
  }) async {
    logins.add(login);
    preferences.add((language: language, timeZone: timeZone, font: font));
  }

  @override
  Future<String?> uploadIcon(
    String token,
    String userUuid,
    Uint8List png,
  ) async {
    icons.add(png.length);
    return 'icon-1';
  }

  @override
  Future<DirectoryUser> readDirectoryUser(String token, String uuid) async {
    return DirectoryUser(
      uuid: uuid,
      role: 'User',
      status: 'Active',
      publicKey: 'key',
      login: remoteLogin,
      language: remoteLanguage,
      timeZone: remoteTimeZone,
      font: remoteFont,
      iconUuid: remoteIcon == null ? null : 'icon-remote',
    );
  }

  @override
  Future<Uint8List> icon(String token, String uuid) async =>
      remoteIcon ?? Uint8List(0);

  @override
  Future<Map<String, Object?>> notificationSettings(String token) async {
    return remoteAlerts;
  }

  @override
  Future<void> updateNotificationSettings(
    String token,
    Map<String, Object?> patch,
  ) async {
    alerts.add(patch);
    if (alertsError case final error?) throw error;
  }
}

class _PendingAvatarApi extends _LoginProfileApi {
  final started = Completer<void>();
  final download = Completer<Uint8List>();

  @override
  Future<DirectoryUser> user(String token, String uuid) async =>
      DirectoryUser.fromJson({'uuid': uuid, 'icon_uuid': 'avatar'});

  @override
  Future<Uint8List> icon(String token, String uuid) {
    started.complete();
    return download.future;
  }
}

class _LoginProfileApi extends _ProfileApi {
  int challenges = 0;
  int profileReads = 0;
  Object? profileError;
  Completer<void>? challengeBarrier;
  final challengeStarted = Completer<void>();
  Completer<void>? peerUrlsBarrier;
  Completer<void>? profileBarrier;
  Completer<void>? alertsBarrier;
  final profileStarted = Completer<void>();

  @override
  Future<String> challenge(String hashPublicKey) async {
    challenges++;
    if (!challengeStarted.isCompleted) challengeStarted.complete();
    await challengeBarrier?.future;
    return super.challenge(hashPublicKey);
  }

  @override
  Future<DirectoryUser> readDirectoryUser(String token, String uuid) async {
    profileReads++;
    if (!profileStarted.isCompleted) profileStarted.complete();
    if (profileError case final error?) throw error;
    await profileBarrier?.future;
    return super.readDirectoryUser(token, uuid);
  }

  @override
  Future<Map<String, Object?>> notificationSettings(String token) async {
    await alertsBarrier?.future;
    return super.notificationSettings(token);
  }

  @override
  Future<InstancePortrait> portrait(String token) async =>
      const InstancePortrait(url: _favorite, version: '1.6.0');

  @override
  Future<({int total, List<String> items})> peerUrls({
    required int offset,
    required int limit,
  }) async {
    await peerUrlsBarrier?.future;
    return (total: 0, items: <String>[]);
  }

  @override
  Future<({int total, List<PeerHead> items})> peers({
    required int offset,
    required int limit,
  }) async => (total: 0, items: <PeerHead>[]);

  @override
  Future<Map<String, Object?>> errorCodes(String token) async => {};
}

int _crc32(List<int> data) {
  var crc = 0xffffffff;
  for (final byte in data) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      if ((crc & 1) == 1) {
        crc = (crc >> 1) ^ 0xedb88320;
      } else {
        crc >>= 1;
      }
    }
  }
  return (crc ^ 0xffffffff) & 0xffffffff;
}
