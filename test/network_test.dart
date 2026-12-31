import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pepeunit_client/account/identity.dart';
import 'package:pepeunit_client/account/vault.dart';
import 'package:pepeunit_client/account/vault_store.dart';
import 'package:pepeunit_client/api/pepeunit_api.dart';
import 'package:pepeunit_client/app_model.dart';
import 'package:pepeunit_client/features/network/instance_page.dart';
import 'package:pepeunit_client/app_scope.dart';
import 'package:pepeunit_client/features/workspace/catalog_page.dart';
import 'package:pepeunit_client/features/workspace/workspace_page.dart';
import 'package:pepeunit_client/instances/directory_user.dart';
import 'package:pepeunit_client/instances/instance.dart';
import 'package:pepeunit_client/instances/network_view.dart';
import 'package:pepeunit_client/instances/overview_resources.dart';
import 'package:pepeunit_client/instances/portrait.dart';
import 'package:pepeunit_client/instances/session.dart';
import 'package:pepeunit_client/instances/settings_catalog.dart';
import 'package:pepeunit_client/locale/failure.dart';
import 'package:pepeunit_client/main.dart';
import 'package:pepeunit_client/navigation/browser_tab.dart';

import 'support/local_account.dart';

const _unit = 'https://unit.pepeunit.com$instancePath';
const _dc = 'https://dcunit.pepeunit.com$instancePath';

MemoryVaultStore _sessions(List<String> urls) {
  final store = MemoryVaultStore();
  useLocalAccount(store.vault);
  for (final url in urls) {
    store.vault.instances.add(
      InstanceRecord(
        url: url,
        userUuid: 'user',
        token: 'jwt-${instanceHost(url)}',
      ),
    );
  }
  return store;
}

void main() {
  test('legacy search lists are ignored without losing saved addresses', () {
    final vault = Vault.fromJson({
      'allow': [mainInstanceUrl],
      'deny': [devInstanceUrl],
      'pinned': [_dc],
    });
    final model = AppModel(store: MemoryVaultStore())..vault = vault;
    addTearDown(model.dispose);
    expect(model.visibleInstances(), isEmpty);
    useLocalAccount(vault);
    expect(
      model.visibleInstances(),
      containsAll([...defaultInstanceUrls, _dc]),
    );
    final saved = vault.copy().toJson();
    expect(saved['pinned'], [_dc]);
    expect(saved.containsKey('allow'), isFalse);
    expect(saved.containsKey('deny'), isFalse);
  });

  test('search hides blocked by default and allows clearing all statuses', () {
    final query = NetworkQuery();
    expect(query.trust, {'Trust', 'Pending'});
    expect(query.matches(_unit, null), isTrue);
    expect(query.matches(_unit, 'Blocking'), isFalse);
    query.text = 'https://unit.pepeunit.com';
    expect(query.matches(_unit, 'Trust'), isTrue);
    expect(query.matches(_dc, 'Trust'), isFalse);
    query.toggleTrust('Blocking');
    expect(query.matches(_unit, 'Blocking'), isTrue);
    query.toggleTrust('Trust');
    query.toggleTrust('Pending');
    expect(query.trust, {'Blocking'});
    query.toggleTrust('Blocking');
    expect(query.trust, isEmpty);
    expect(query.matches(_unit, 'Blocking'), isFalse);
    expect(query.matches(_unit, null), isFalse);
  });

  test('rings keep their order and the last scale tick pages', () {
    expect(hexDisk(0), [(0, 0)]);
    expect(hexDisk(1), [
      (0, 0),
      (0, -1),
      (1, -1),
      (0, 1),
      (-1, 1),
      (-1, 0),
      (1, 0),
    ]);
    expect(hexDisk(1, wide: true), [
      (0, 0),
      (-1, 0),
      (1, 0),
      (0, -1),
      (1, -1),
      (0, 1),
      (-1, 1),
    ]);
    expect(hexDisk(2).skip(7), [
      (0, -2),
      (1, -2),
      (2, -2),
      (0, 2),
      (-1, 2),
      (-2, 2),
      (-1, -1),
      (-2, 0),
      (-2, 1),
      (2, -1),
      (2, 0),
      (1, 1),
    ]);
    expect(hexDisk(3).length, 37);
    expect(hexDisk(3).toSet().length, 37);
    expect(hexDisk(3)[19], (0, -3));
    expect(hexDisk(3)[32], (3, -2));
    expect(hexDisk(3)[34], (3, 0));
    expect(nextHex(const [(0, 0), (0, 1), (0, -1), (1, -1)]), (-1, 1));
    expect(nextHex(const [(0, 0), (0, 1), (0, -1), (1, -1)], wide: true), (
      -1,
      0,
    ));
    final loose = cardBoard(const ['custom']);
    expect(
      (
        loose.firstWhere((slot) => slot.id == 'custom').q,
        loose.firstWhere((slot) => slot.id == 'custom').r,
      ),
      (0, -1),
    );
    expect(
      (
        loose.firstWhere((slot) => slot.id == 'back').q,
        loose.firstWhere((slot) => slot.id == 'back').r,
      ),
      (0, 0),
    );

    final quiet = networkBoard(target: null);
    expect(quiet.slots.map((slot) => slot.id), ['idle', 'search', 'back']);
    expect(quiet.slots.any((slot) => slot.id == 'instance'), isFalse);
    expect(quiet.canZoomIn, isFalse);
    expect(quiet.slots.firstWhere((slot) => slot.id == 'idle').q, 0);
    expect(quiet.slots.firstWhere((slot) => slot.id == 'idle').r, -1);
    expect(quiet.slots.firstWhere((slot) => slot.id == 'back').q, 0);
    expect(quiet.slots.firstWhere((slot) => slot.id == 'back').r, 0);
    expect(quiet.slots.firstWhere((slot) => slot.id == 'search').q, 1);
    expect(quiet.slots.firstWhere((slot) => slot.id == 'search').r, -1);
    final placed = cardBoard(const ['identity', 'metrics', 'settings']);
    final back = placed.firstWhere((slot) => slot.id == 'back');
    expect((back.q, back.r), (0, 0));
    expect(
      (
        placed.firstWhere((slot) => slot.id == 'identity').q,
        placed.firstWhere((slot) => slot.id == 'identity').r,
      ),
      (0, -1),
    );
    expect(
      (
        placed.firstWhere((slot) => slot.id == 'metrics').q,
        placed.firstWhere((slot) => slot.id == 'metrics').r,
      ),
      (1, -1),
    );
    expect(
      (
        placed.firstWhere((slot) => slot.id == 'settings').q,
        placed.firstWhere((slot) => slot.id == 'settings').r,
      ),
      (0, 1),
    );

    final many = [
      for (var i = 0; i < 40; i++) 'https://h$i.example$instancePath',
    ];
    final aimed = networkBoard(target: devInstanceUrl);
    expect(
      aimed.slots.firstWhere((slot) => slot.id == 'target').url,
      devInstanceUrl,
    );
    final first = searchBoard(tick: 1, urls: many, page: 0);
    expect(first.slots.any((slot) => slot.id == 'settings'), isFalse);
    expect(first.slots.any((slot) => slot.id == 'add'), isFalse);
    expect(first.slots.any((slot) => slot.id == 'scan-all'), isFalse);
    expect(first.slots.where((slot) => slot.id == 'instance').length, 5);
    expect(first.canZoomIn, isTrue);
    final opened = searchBoard(tick: searchScaleTick, urls: many, page: 0);
    expect(opened.slots.where((slot) => slot.id == 'instance').length, 11);
    expect(opened.slots.length, scaleTickCells(searchScaleTick));
    final outer = searchBoard(tick: scaleTickMax, urls: many, page: 0);
    expect(outer.pages, greaterThan(1));
    expect(outer.slots.any((slot) => slot.id == 'next'), isTrue);
    expect(outer.canZoomIn, isFalse);
    expect(outer.slots.length, scaleTickCells(scaleTickMax));
  });

  test(
    'role decides which instance actions exist without bloating the card',
    () {
      expect(
        cardActions(
          isTarget: true,
          owner: false,
          staff: false,
          telegram: true,
          trust: 'Trust',
        ),
        ['metrics', 'clear'],
      );
      expect(
        cardActions(
          isTarget: true,
          owner: false,
          staff: false,
          signedIn: true,
          telegram: false,
          trust: 'Trust',
        ),
        ['metrics', 'users', 'clear'],
      );
      expect(
        cardActions(
          isTarget: true,
          owner: false,
          staff: true,
          telegram: false,
          trust: 'Trust',
        ),
        ['metrics', 'users', 'clear'],
      );
      final owner = cardActions(
        isTarget: true,
        signedIn: true,
        owner: true,
        staff: true,
        telegram: true,
        trust: 'Trust',
      );
      expect(owner, ['metrics', 'settings', 'users', 'telegram', 'clear']);
      expect(cardBoard(['identity', ...owner]).length, lessThanOrEqualTo(7));
      expect(
        cardBoard([
          'identity',
          ...operationActions(owner: true, staff: true, federation: true),
        ]).length,
        lessThanOrEqualTo(8),
      );
      expect(
        cardBoard([
          'identity',
          ...operationActions(owner: false, staff: true, federation: true),
        ]).length,
        lessThanOrEqualTo(7),
      );
      expect(tuneActions(owner: true), [
        'settings',
        'dashboard',
        'ops',
        'track',
      ]);
      expect(ownerSettingSections, [
        'instance',
        'mqtt',
        'datapipe',
        'notifications',
        'telegram',
        'icon',
      ]);
      expect(tuneActions(owner: false), isEmpty);
      expect(operationActions(owner: true, staff: true, federation: true), [
        'tests',
        'scan-all',
        'update-repos',
        'update-units',
        'reboot',
      ]);
      expect(operationActions(owner: false, staff: true, federation: true), [
        'scan-all',
        'update-repos',
      ]);
      expect(
        cardActions(
          isTarget: false,
          signedIn: true,
          owner: false,
          staff: true,
          telegram: true,
          trust: 'Pending',
        ),
        ['metrics', 'peer', 'target'],
      );
      expect(
        memberActions(
          owner: false,
          staff: false,
          role: 'User',
          status: 'Active',
        ),
        isEmpty,
      );
      expect(
        memberActions(
          owner: false,
          staff: true,
          role: 'User',
          status: 'Active',
        ),
        ['block'],
      );
      expect(
        memberActions(owner: true, staff: true, role: 'User', status: 'Active'),
        ['grant', 'block'],
      );
      expect(
        memberActions(
          owner: true,
          staff: true,
          role: 'Admin',
          status: 'Blocked',
        ),
        ['revoke', 'unblock'],
      );
      expect(
        memberActions(
          owner: true,
          staff: true,
          role: 'Owner',
          status: 'Active',
        ),
        isEmpty,
      );
      expect(
        memberActions(
          owner: false,
          staff: true,
          role: 'Owner',
          status: 'Active',
        ),
        isEmpty,
      );
      expect(
        memberActions(
          owner: false,
          staff: true,
          role: 'Owner',
          status: 'Blocked',
        ),
        ['unblock'],
      );
      final people = UserQuery();
      expect(people.roles, {'User', 'Admin', 'Owner'});
      expect(people.statuses, {'Active'});
      expect(people.order, 'desc');
      expect(people.toggleStatus('Blocked'), isTrue);
      expect(people.statuses, {'Active', 'Blocked'});
      expect(people.toggleStatus('Active'), isTrue);
      expect(people.toggleStatus('Blocked'), isTrue);
      expect(people.statuses, isEmpty);
      expect(people.toggleRole('Admin'), isTrue);
      expect(people.toggleRole('Owner'), isTrue);
      expect(people.toggleRole('User'), isTrue);
      expect(people.roles, isEmpty);
      expect(people.setOrder('asc'), isTrue);
      expect(people.setOrder('asc'), isFalse);
      expect(people.order, 'asc');
      expect(headPageLimit(1), 4);
      expect(headPageLimit(searchScaleTick), 10);
      expect(headPageLimit(scaleTickMax), 16);
      expect(
        pageWindowText(offset: 0, limit: 16, count: 40, ofWord: 'из'),
        '1-16 из 40',
      );
      expect(
        pageWindowText(offset: 0, limit: 34, count: 40, ofWord: 'из'),
        '1-34 из 40',
      );
      expect(
        pageWindowText(offset: 16, limit: 16, count: 40, ofWord: 'из'),
        '17-32 из 40',
      );
      expect(
        pageWindowText(offset: 34, limit: 34, count: 80, ofWord: 'из'),
        '35-68 из 80',
      );
      expect(
        pageWindowText(offset: 0, limit: 16, count: 0, ofWord: 'of'),
        '0 of 0',
      );
      expect(listCanBack(offset: 0, count: 10), isFalse);
      expect(listCanForward(offset: 0, limit: 16, count: 10), isFalse);
      expect(listCanForward(offset: 0, limit: 16, count: 20), isTrue);
      expect(listCanBack(offset: 16, count: 20), isTrue);
      expect(listCanForward(offset: 0, limit: 34, count: 20), isFalse);
      expect(listCanForward(offset: 0, limit: 34, count: 40), isTrue);
      expect(
        pageShift(direction: 1, offset: 0, limit: 15, count: 16, capacity: 15),
        15,
      );
      expect(
        pageShift(direction: 1, offset: 0, limit: 16, count: 16, capacity: 16),
        isNull,
      );
      expect(
        pageWindowText(offset: 0, limit: 16, count: 0, ofWord: 'of'),
        '0 of 0',
      );
      final narrow = usersBoard(
        tick: searchScaleTick,
        uuids: [for (var i = 0; i < 16; i++) 'u$i'],
      );
      expect(narrow.slots.where((slot) => slot.id == 'user').length, 0);
      expect(
        narrow.slots.where((slot) => slot.id.startsWith('user:')).length,
        10,
      );
      expect(narrow.slots.firstWhere((slot) => slot.id == 'back').q, 0);
      expect(narrow.slots.firstWhere((slot) => slot.id == 'back').r, 0);
      expect(narrow.slots.firstWhere((slot) => slot.id == 'query').r, -1);
      expect(narrow.canZoomIn, isTrue);
      final wideRing = usersBoard(
        tick: scaleTickMax,
        uuids: [for (var i = 0; i < 34; i++) 'u$i'],
      );
      expect(
        wideRing.slots.where((slot) => slot.id.startsWith('user:')).length,
        16,
      );
      expect(wideRing.canZoomIn, isFalse);
      expect(wideRing.slots.length, scaleTickCells(scaleTickMax));
      expect(
        DirectoryUser.fromJson({
          'uuid': 'u',
          'role': 'Admin',
          'status': 'Blocked',
          'public_key': 'abc',
          'login': '  pepe  ',
          'icon_uuid': '',
        }).login,
        'pepe',
      );
      expect(peerActions(trust: 'Pending', federation: true), [
        'trust',
        'block',
        'delete',
      ]);
      expect(peerActions(trust: 'Trust', federation: true), [
        'block',
        'scan',
        'delete',
      ]);
      expect(
        peerActions(trust: 'Trust', federation: false),
        isNot(contains('scan')),
      );
    },
  );

  test('guest navigation ignores saved targets and sessions', () {
    for (final id in [
      'units',
      'dashboards',
      'alerts',
      'registry',
      'peers',
      'links',
    ]) {
      expect(
        menuSectionEnabled(id, hasKey: false, hasTarget: true, signedIn: true),
        isFalse,
        reason: id,
      );
    }
    for (final id in ['people', 'library']) {
      expect(
        menuSectionEnabled(
          id,
          hasKey: false,
          hasTarget: false,
          signedIn: false,
        ),
        isTrue,
        reason: id,
      );
    }
  });

  test('menu follows the signed-in target', () {
    const signed = true;
    expect(
      menuSectionEnabled(
        'library',
        hasKey: true,
        hasTarget: false,
        signedIn: false,
      ),
      isTrue,
    );
    expect(
      menuSectionEnabled(
        'peers',
        hasKey: true,
        hasTarget: false,
        signedIn: false,
      ),
      isTrue,
    );
    expect(
      menuSectionEnabled(
        'people',
        hasKey: true,
        hasTarget: false,
        signedIn: false,
      ),
      isTrue,
    );
    expect(
      menuSectionEnabled(
        'units',
        hasKey: true,
        hasTarget: false,
        signedIn: signed,
      ),
      isFalse,
    );
    expect(
      menuSectionEnabled(
        'units',
        hasKey: true,
        hasTarget: true,
        signedIn: false,
      ),
      isFalse,
    );
    expect(
      menuSectionEnabled(
        'units',
        hasKey: true,
        hasTarget: true,
        signedIn: signed,
      ),
      isTrue,
    );
    expect(
      menuSectionEnabled(
        'alerts',
        hasKey: true,
        hasTarget: false,
        signedIn: signed,
      ),
      isFalse,
    );
    expect(
      menuSectionEnabled(
        'dashboards',
        hasKey: true,
        hasTarget: true,
        signedIn: signed,
      ),
      isTrue,
    );
    expect(
      menuSectionEnabled(
        'alerts',
        hasKey: true,
        hasTarget: true,
        signedIn: signed,
      ),
      isTrue,
    );
  });

  test('an unauthorized target locks every signed section', () {
    for (final id in ['units', 'dashboards', 'alerts', 'registry']) {
      expect(
        menuSectionEnabled(id, hasKey: true, hasTarget: true, signedIn: false),
        isFalse,
        reason: id,
      );
    }
    for (final id in ['people', 'peers', 'library']) {
      expect(
        menuSectionEnabled(id, hasKey: true, hasTarget: true, signedIn: false),
        isTrue,
        reason: id,
      );
    }
  });

  test('settings cover every owner field once and honor flag locks', () {
    final keys = [
      for (final category in settingCategories)
        for (final field in category.fields) field.key,
    ];
    expect(keys.toSet().length, keys.length);
    expect(keys.length, 67);
    expect(
      settingCategory('instance-flags')!.fields.map((field) => field.key),
      contains(registrationFlag),
    );
    expect(
      keys,
      containsAll([
        'pu_instance_grpc_timeout',
        'pu_instance_unit_io_ttl',
        'pu_instance_ntp_tolerance',
        'pu_instance_federation_publication_interval',
      ]),
    );
    expect(keys, isNot(contains('pu_ff_prometheus_enable')));
    for (final category in settingCategories) {
      expect(category.fields.length, lessThanOrEqualTo(6));
      if (category.id != 'instance') {
        expect(category.links.length, lessThanOrEqualTo(6));
      }
    }
    expect(settingCategory('instance')!.links.length, 9);
    final rest = settingCategory('rest')!;
    expect(rest.links, isEmpty);
    expect(rest.fields.map((field) => field.key), [
      'pu_http_limit_mode',
      'pu_http_global_rps',
      'pu_http_anonymous_rps',
      'pu_http_agent_rps',
    ]);
    expect(parseSetting(rest.fields.first, 'enforce'), 'enforce');
    final reachable = <String>{};
    void walk(String id) {
      final category = settingCategory(id);
      if (category == null || !reachable.add(id)) return;
      for (final link in category.links) {
        walk(link);
      }
    }

    for (final id in [...ownerSettingSections, 'resource-limits']) {
      walk(id);
    }
    expect(reachable, settingCategories.map((c) => c.id).toSet());
    expect(keys, contains('pu_ff_telegram_bot_enable'));
    expect(keys, contains('pu_telegram_token'));
    expect(keys, isNot(contains('icon_uuid')));
    final users = settingCategory('users')!.fields.first;
    expect(parseSetting(users, '0'), isNull);
    expect(settingIssue(users, '0', 'ru'), 'Вне диапазона 1..1000000');
    final keepalive = settingCategory('datapipe-link')!.fields.first;
    expect(parseSetting(keepalive, '0'), isNull);
    expect(parseSetting(keepalive, '1'), 1);
    expect(parseSetting(keepalive, '600'), 600);
    expect(settingIssue(keepalive, '0', 'ru'), 'Вне диапазона 1..600');
    final mqttKeepalive = settingCategory('mqtt-basic')!.fields.first;
    expect(parseSetting(mqttKeepalive, '0'), isNull);
    expect(parseSetting(mqttKeepalive, '1'), 1);
    expect(parseSetting(mqttKeepalive, '600'), 600);
    expect(settingIssue(mqttKeepalive, '0', 'ru'), 'Вне диапазона 1..600');
    final repoSyncInterval = settingCategory('registry')!.fields.first;
    expect(parseSetting(repoSyncInterval, '0'), isNull);
    expect(parseSetting(repoSyncInterval, '1'), 1);
    expect(parseSetting(repoSyncInterval, '1800'), 1800);
    expect(settingIssue(repoSyncInterval, '0', 'ru'), 'Вне диапазона 1..1800');
    final cipherMax = settingCategory('instance-basic')!.fields.first;
    expect(parseSetting(cipherMax, '99999'), isNull);
    expect(parseSetting(cipherMax, '100000'), 100000);
    expect(parseSetting(cipherMax, '5000000'), 5000000);
    expect(
      settingIssue(cipherMax, '99999', 'ru'),
      'Вне диапазона 100000..5000000',
    );
    expect(settingIssue(users, '16', 'ru'), isNull);
    expect(parseSetting(users, '16'), 16);
    final emailField = settingCategory('contacts')!.fields.first;
    expect(parseSetting(emailField, 'not-an-email'), isNull);
    expect(
      parseSetting(emailField, 'owner@pepeunit.com'),
      'owner@pepeunit.com',
    );
    final link = settingCategory('telegram-link')!;
    const ready = {
      'pu_telegram_token': '123456:ABC-def',
      'pu_telegram_bot_mode': 'webhook',
      'pu_telegram_bot_link': 'https://t.me/bot',
      'pu_telegram_git_hash_length': 8,
      'pu_telegram_proxy_url': 'socks5://127.0.0.1:9050',
    };
    expect(settingFieldsReady(link, const {}), isFalse);
    expect(settingFieldsReady(link, ready), isTrue);
    expect(
      settingFieldsReady(link, {...ready, 'pu_telegram_token': 'bad'}),
      isFalse,
    );
    expect(
      settingSectionOpen(settingCategory('datapipe-basic')!, const {}),
      isFalse,
    );
    expect(
      settingSectionOpen(settingCategory('datapipe-link')!, {
        'pu_ff_datapipe_enable': true,
      }),
      isTrue,
    );
    expect(settingCategory('notifications')!.fields, isEmpty);
    final basic = settingCategory('notifications-basic')!;
    expect(settingSectionOpen(basic, const {}), isTrue);
    expect(basic.fields.map((field) => field.key), [
      'pu_notification_data_pipe_alert_batch',
      'pu_notification_small_text_limit',
      'pu_notification_stream_maxlen',
    ]);
    expect(
      settingSectionOpen(settingCategory('notifications-telegram')!, const {}),
      isFalse,
    );
    expect(
      settingSectionOpen(settingCategory('notifications-telegram')!, {
        'pu_ff_telegram_bot_enable': true,
      }),
      isTrue,
    );
    expect(
      settingSectionOpen(settingCategory('telegram-look')!, {
        'pu_ff_telegram_bot_enable': false,
      }),
      isFalse,
    );
  });

  test('Telegram polling can be enabled without a proxy', () {
    final connection = settingCategory('telegram-link')!;
    const settings = {
      'pu_ff_telegram_bot_enable': false,
      'pu_telegram_token': '123456:ABC-def',
      'pu_telegram_bot_mode': 'pooling',
      'pu_telegram_bot_link': 'https://t.me/bot',
      'pu_telegram_git_hash_length': 8,
      'pu_telegram_proxy_url': '',
    };
    expect(settingFieldsReady(connection, settings), isTrue);
    expect(
      settingFieldsReady(connection, {...settings, 'pu_telegram_bot_link': ''}),
      isFalse,
    );
  });

  test('peer pages stop at the reported total', () async {
    final seen = <int>[];
    final urls = await collectPages<String>(
      fetch: (offset) async {
        seen.add(offset);
        const all = ['a', 'b', 'c'];
        return (total: all.length, items: all.skip(offset).take(2).toList());
      },
    );
    expect(urls, ['a', 'b', 'c']);
    expect(seen, [0, 2]);
  });

  test('a small page size keeps the arrows and caps what the screen fits', () {
    // The last scale tick fits 16 cards, but the instance gives 5 per page.
    expect(capacityUnder(16, null), 16);
    expect(capacityUnder(16, 100), 16);
    expect(capacityUnder(16, 5), 5);
    expect(capacityUnder(16, 0), 16);
    expect(listCanForward(offset: 0, limit: 5, count: 10), isFalse);
    expect(listCanForward(offset: 0, limit: 5, count: 10, cap: 5), isTrue);
    expect(listCanBack(offset: 5, count: 10), isFalse);
    expect(listCanBack(offset: 5, count: 10, cap: 5), isTrue);
    expect(
      pageShift(
        direction: 1,
        offset: 0,
        limit: 5,
        count: 10,
        capacity: capacityUnder(16, 5),
      ),
      5,
    );
  });

  test('the portrait carries the limits the client checks before asking', () {
    final portrait = portraitFromJson({
      'settings': {
        'pu_instance_max_pagination_size': 25,
        'pu_mqtt_max_payload_size': 64,
        'pu_datapipe_limit_unit_io_per_one_panel': 6,
      },
    }, url: _unit);
    expect(portrait.pagination, 25);
    expect(portrait.mqttMaxPayloadKb, 64);
    expect(portrait.panelNodeLimit, 6);
    final changed = portrait.applySettings({
      'pu_mqtt_max_payload_size': 128,
      'pu_datapipe_limit_unit_io_per_one_panel': 8,
    });
    expect(changed.mqttMaxPayloadKb, 128);
    expect(changed.panelNodeLimit, 8);
    expect(changed.pagination, 25);
    expect(portraitFromJson(const {}, url: _unit).mqttMaxPayloadKb, isNull);
  });

  test('the model reads page size, payload and panel limits of the target', () {
    final model = AppModel(
      store: MemoryVaultStore(),
      api: (origin) => _DirectoryApi(origin),
      hostedUrl: () async => null,
    );
    expect(model.pageLimit, 100);
    expect(model.payloadLimitBytes, isNull);
    expect(model.panelNodeLimit, isNull);
    model.vault.instances.add(InstanceRecord(url: _unit, active: true));
    model.portraits[_unit] = InstancePortrait(
      url: _unit,
      pagination: 5,
      mqttMaxPayloadKb: 2,
      panelNodeLimit: 3,
    );
    expect(model.pageLimit, 5);
    expect(model.pageCapacity(16), 5);
    expect(model.pageCapacity(3), 3);
    expect(model.payloadLimitBytes, 2048);
    expect(model.panelNodeLimit, 3);
  });

  test('a loopback target yields to the hosted instance', () async {
    final store = _sessions([devInstanceUrl]);
    store.vault.instances.add(
      InstanceRecord(url: 'http://localhost:1234$instancePath', active: true),
    );
    final model = AppModel(
      store: store,
      api: (origin) => _DirectoryApi(origin),
      hostedUrl: () async => devInstanceUrl,
    );
    await model.load();
    expect(model.target?.url, devInstanceUrl);
    expect(
      model.vault.instances.any(
        (instance) => instance.url.contains('localhost'),
      ),
      isFalse,
    );
  });

  test(
    'without a favorite the built-in instances appear after sign-in',
    () async {
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (origin) => _DirectoryApi(origin),
        hostedUrl: () async => null,
      );
      await model.load();
      expect(model.target, isNull);
      expect(model.visibleInstances(), isEmpty);
      await model.adoptIdentity(Identity.generate());
      expect(model.visibleInstances(), containsAll(defaultInstanceUrls));
    },
  );

  test('a hosted address is the favorite, an empty one is not', () async {
    final hosted = AppModel(
      store: _sessions([mainInstanceUrl]),
      api: (origin) => _DirectoryApi(origin),
      hostedUrl: () async => mainInstanceUrl,
    );
    await hosted.load();
    expect(hosted.target?.url, mainInstanceUrl);
    final empty = AppModel(
      store: MemoryVaultStore(),
      api: (origin) => _DirectoryApi(origin),
      hostedUrl: () async => null,
    );
    await empty.load();
    expect(empty.target, isNull);
  });

  test('removed profile endpoints are ignored as hosted addresses', () async {
    for (final path in [
      '/pepeunit/api/v1/instances/current',
      '/api/v1/instances/current/',
    ]) {
      final store = MemoryVaultStore();
      final model = AppModel(
        store: store,
        api: (origin) => _DirectoryApi(origin),
        hostedUrl: () async => 'https://unit.pepeunit.com$path',
      );
      addTearDown(model.dispose);

      await model.load();

      expect(model.target, isNull);
      expect((await store.read()).target, isNull);
    }
  });

  test('a saved favorite takes precedence over INSTANCE_URL', () async {
    final store = MemoryVaultStore()
      ..vault = Vault(instances: [InstanceRecord(url: _dc, active: true)]);
    final model = AppModel(
      store: store,
      api: (origin) => _DirectoryApi(origin),
      hostedUrl: () async => 'https://unit.pepeunit.com',
    );
    addTearDown(model.dispose);

    await model.load();

    expect(model.target?.url, _dc);
  });

  test('first sign-in obtains a JWT before reading the hosted instance and its embedded icon', () async {
    final requests = <http.Request>[];
    final key = Identity.generate();
    final payload = base64Url.encode(utf8.encode('{"uuid":"user"}'));
    final token = 'h.$payload.s';
    var registered = false;
    final model = AppModel(
      store: MemoryVaultStore(),
      hostedUrl: () async => _unit,
      iconDisk: () async => null,
      client: MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path == '$apiV1Path/users') registered = true;
        if (path == '$apiV1Path/auth/challenge' && !registered) {
          return http.Response('{"error_code":933100}', 422);
        }
        final data = switch (path) {
          '$apiV1Path/auth/challenge' => {'challenge': 'challenge'},
          '$apiV1Path/auth/token' => {'token': token},
          '$apiV1Path/users/user' => {'uuid': 'user', 'role': 'User'},
          instancePath => {
            'version': '1.7.0',
            'icon_uuid': 'icon',
            'image_bin': 'AQID',
          },
          '$apiV1Path/peers' => {'peers': [], 'total_count': 0},
          _ => <String, Object?>{},
        };
        return http.Response(jsonEncode(data), 200);
      }),
    );
    addTearDown(model.dispose);
    await model.load();
    await model.refreshTarget();
    expect(requests, isEmpty);
    expect(model.target, isNull);
    await http.runWithClient(() async {
      await model.adoptIdentity(key);
      await Future<void>.delayed(Duration.zero);
    }, () => MockClient((_) async => http.Response('', 403)));
    expect(model.networkFailure, isNull);
    expect(model.iconOf(_unit), [1, 2, 3]);
    expect(requests.take(6).map((r) => r.url.path), [
      '$apiV1Path/auth/challenge',
      '$apiV1Path/users',
      '$apiV1Path/auth/challenge',
      '$apiV1Path/auth/token',
      '$apiV1Path/users/user',
      instancePath,
    ]);
    for (final request in requests.skip(4)) {
      expect(request.url.host, instanceHost(_unit));
      expect(request.headers['x-auth-token'], token);
      expect(request.url.path, isNot(contains('/icons/')));
    }
    await model.signOut();
    expect(model.iconOf(_unit), isNull);
    expect(model.target?.signedIn, isFalse);
    expect(model.visibleInstances(), isEmpty);
    expect(model.canReadInstanceOverview(_unit), isFalse);
    final before = requests.length;
    await model.refreshTarget();
    await model.loadNetworkAvatars([_unit]);
    expect(requests, hasLength(before));
  });

  test(
    'sign-out discards an in-flight instance response and skips the icon',
    () async {
      final response = Completer<http.Response>();
      final started = Completer<void>();
      final calls = <http.Request>[];
      final store = MemoryVaultStore()
        ..vault = Vault(
          publicKey: 'key',
          secretKey: 'secret',
          instances: [
            InstanceRecord(
              url: _unit,
              active: true,
              token: 'token',
              userUuid: 'user',
            ),
          ],
        );
      final model = AppModel(
        store: store,
        hostedUrl: () async => null,
        iconDisk: () async => null,
        client: MockClient((request) async {
          calls.add(request);
          if (request.url.path == instancePath) started.complete();
          return switch (request.url.path) {
            '$apiV1Path/users/user' => http.Response(
              '{"uuid":"user","role":"User"}',
              200,
            ),
            instancePath => response.future,
            '$apiV1Path/icons/favorite' => http.Response.bytes([42], 200),
            _ => http.Response('{}', 200),
          };
        }),
      );
      addTearDown(model.dispose);
      await model.load(waitForNetwork: false);
      await started.future;
      expect(model.targetProfilePending, isTrue);
      await model.signOut();
      response.complete(
        http.Response('{"version":"1.7.0","icon_uuid":"favorite"}', 200),
      );
      await Future<void>.delayed(Duration.zero);
      expect(model.signedIn, isFalse);
      expect(model.targetProfilePending, isFalse);
      expect(model.iconOf(_unit), isNull);
      expect(model.portraitOf(_unit), isNull);
      expect(calls.map((r) => r.url.path), [
        '$apiV1Path/users/user',
        instancePath,
      ]);
      expect(calls.where((r) => r.url.path == instancePath), hasLength(1));
      for (final request in calls) {
        expect(request.headers['x-auth-token'], 'token');
      }
    },
  );

  test(
    'local add requires a key and does not contact the remote server',
    () async {
      final api = _QuietApi();
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        hostedUrl: () async => null,
      );
      await model.load();
      await expectLater(
        model.rememberInstance(_unit),
        throwsA(isA<LocalFailure>()),
      );
      await expectLater(
        model.selectTarget(_unit),
        throwsA(isA<LocalFailure>()),
      );
      expect(model.target, isNull);
      expect(model.vault.pinned, isEmpty);
      useLocalAccount(model.vault);
      await model.rememberInstance('https://unit.pepeunit.com');
      await model.loadInstancePortrait(_unit);
      expect(api.portraits, 0);
      expect(api.created, isEmpty);
      expect(model.vault.pinned, [_unit]);
      expect(model.portraitOf(_unit), isNull);
      expect(model.visibleInstances(), contains(_unit));
    },
  );

  test(
    'each remote portrait and icon uses only the session for its own host',
    () async {
      final client = MockClient((request) async {
        final uri = request.url;
        if (uri.path == instancePath || uri.path.contains('/icons/')) {
          expect(request.headers['x-auth-token'], 'jwt-${uri.host}');
        }
        return switch (uri.path) {
          '$apiV1Path/users/user' => http.Response(
            '{"uuid":"user","role":"User"}',
            200,
          ),
          instancePath => http.Response(
            jsonEncode({
              'version': uri.host == 'dcunit.pepeunit.com' ? '1.5.9' : '1.6.0',
              'icon_uuid': 'instance-icon',
            }),
            200,
          ),
          '$apiV1Path/peers' => http.Response('{}', 403),
          '$apiV1Path/peers/addresses' => http.Response(
            jsonEncode({
              'urls': [_dc],
            }),
            200,
          ),
          '$apiV1Path/icons/instance-icon' => http.Response.bytes([42], 200),
          _ => http.Response('{}', 200),
        };
      });
      final model = AppModel(
        store: _sessions([mainInstanceUrl, _dc, _unit]),
        hostedUrl: () async => mainInstanceUrl,
        client: client,
        iconDisk: () async => null,
      );
      addTearDown(model.dispose);

      await model.load();

      expect(model.networkFailure, contains('403'));
      expect(model.visibleInstances(), contains(_dc));
      expect(model.portraitOf(_dc)?.version, '1.5.9');
      expect(model.iconOf(_dc), [42]);
      expect(model.iconOf(mainInstanceUrl), [42]);

      await model.loadInstancePortrait(_unit);

      expect(model.portraitOf(_unit)?.version, '1.6.0');
      expect(model.iconOf(_unit), [42]);
      expect(model.vault.pinned, isEmpty);
      expect(model.target?.url, mainInstanceUrl);

      await model.selectTarget(_dc);

      expect(model.discovered, isEmpty);
      expect(model.networkFailure, contains('1.5.9'));
    },
  );

  test('only the owner can post a tracked peer', () async {
    final api = _QuietApi();
    final store = MemoryVaultStore();
    store.vault = Vault.fromJson({
      'instances': [
        {'url': devInstanceUrl, 'active': true, 'role': 'User'},
      ],
    });
    final model = AppModel(
      store: store,
      api: (_) => api,
      hostedUrl: () async => devInstanceUrl,
    );
    await model.load();
    await expectLater(
      model.trackInstance('https://unit.pepeunit.com'),
      throwsA(isA<StateError>()),
    );
    expect(api.created, isEmpty);
    model.target!.role = 'Owner';
    model.target!.token = 'token';
    model.target!.userUuid = 'user-1';
    await model.trackInstance('https://unit.pepeunit.com');
    expect(api.created, [_unit]);
  });

  for (final track in [false, true]) {
    final path = track ? '/peers/track' : '/peers/add';
    testWidgets('a phone can confirm the address at $path', (tester) async {
      final platform = tester.binding.platformDispatcher;
      platform.defaultRouteNameTestValue = path;
      addTearDown(platform.clearDefaultRouteNameTestValue);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      final api = _QuietApi();
      final store = MemoryVaultStore();
      useLocalAccount(store.vault);
      if (track) {
        store.vault.instances.add(
          InstanceRecord(
            url: devInstanceUrl,
            token: 'token',
            userUuid: 'user-1',
            role: 'Owner',
            active: true,
          ),
        );
      }
      final model = AppModel(
        store: store,
        api: (_) => api,
        hostedUrl: () async => null,
      );
      await model.load();
      await tester.pumpWidget(
        AppScope(model: model, child: const PepeunitApp(background: false)),
      );
      await tester.pumpAndSettle();

      final confirm = find.bySemanticsLabel('Подтвердить');
      expect(
        tester.getSemantics(confirm).flagsCollection.isEnabled,
        Tristate.isFalse,
      );
      expect(api.created, isEmpty);

      await tester.enterText(
        find.byType(TextField),
        '  https://unit.pepeunit.com  ',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pumpAndSettle();
      await tester.ensureVisible(confirm);
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(524));

      tester.view.physicalSize = const Size(844, 390);
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      await tester.ensureVisible(confirm);
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(170));
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      expect(api.created, track ? [_unit] : isEmpty);
      expect(model.vault.pinned, track ? isEmpty : [_unit]);
      expect(confirm, findsNothing);
    });
  }

  test('a missing user is registered before the challenge is signed', () async {
    final identity = Identity.generate();
    final api = _SessionApi();
    final session = await openSession(api, identity);
    expect(api.registered, isTrue);
    expect(session.role, 'User');
    expect(session.uuid, 'user-1');
  });

  testWidgets('a local key alone does not grant Telegram access', (
    tester,
  ) async {
    final model = AppModel(
      store: MemoryVaultStore(),
      api: (origin) => _DirectoryApi(origin),
      hostedUrl: () async => null,
    );
    addTearDown(model.dispose);
    await model.load();
    useLocalAccount(model.vault);
    model.vault.instances.add(InstanceRecord(url: _unit, active: true));
    model.portraits[_unit] = const InstancePortrait(
      url: _unit,
      version: '1.7.0',
      telegram: true,
      telegramBot: 'https://t.me/example_bot',
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: const MaterialApp(home: InstancePage(url: _unit)),
      ),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in [const Size(1280, 900), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('instance-telegram')), findsNothing);
      expect(find.byIcon(Icons.login_rounded), findsNothing);
      expect(find.byKey(const ValueKey('instance-favorite')), findsOneWidget);
    }
  });

  testWidgets(
    'Telegram requires a signed-in session on the favorite instance',
    (tester) async {
      final api = _DirectoryApi('https://unit.pepeunit.com');
      final model = AppModel(
        store: MemoryVaultStore(),
        api: (_) => api,
        hostedUrl: () async => null,
      );
      addTearDown(model.dispose);
      await model.load();
      await model.adoptIdentity(Identity.generate());
      final favoriteRecord = InstanceRecord(
        url: _unit,
        token: 't',
        userUuid: 'user-1',
        role: 'User',
        active: true,
      );
      model.vault.instances.add(favoriteRecord);
      model.portraits[_unit] = const InstancePortrait(
        url: _unit,
        version: '1.6.0',
        telegram: true,
      );
      await tester.pumpWidget(
        AppScope(
          model: model,
          child: const MaterialApp(home: InstancePage(url: _unit)),
        ),
      );
      await tester.pumpAndSettle();
      final bot = find.byKey(const ValueKey('instance-telegram'));
      final favorite = find.byKey(const ValueKey('instance-favorite'));
      final button = tester.widget<CatalogButton>(bot);
      expect(button.primary, isTrue);
      expect(button.danger, isFalse);
      expect(button.onPressed, isNotNull);
      expect(
        tester.getRect(bot).right,
        lessThan(tester.getRect(favorite).left),
      );
      expect(
        tester.getCenter(bot).dy,
        closeTo(tester.getCenter(favorite).dy, 1),
      );
      expect(find.textContaining('v1.6.0'), findsOneWidget);
      expect(find.text('Управление инстансом'), findsNothing);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpAndSettle();
      expect(tester.widget<CatalogButton>(bot).iconOnly, isTrue);
      expect(
        tester.getRect(bot).right,
        lessThan(tester.getRect(favorite).left),
      );
      favoriteRecord.token = null;
      model.notifyListeners();
      await tester.pumpAndSettle();
      expect(bot, findsNothing);
      favoriteRecord.token = 't';
      favoriteRecord.active = false;
      model.notifyListeners();
      await tester.pumpAndSettle();
      expect(bot, findsNothing);
      expect(favorite, findsOneWidget);
    },
  );

  testWidgets('the network catalog and instance actions follow the session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var integrationTests = 0;
    final model = AppModel(
      store: _sessions([devInstanceUrl]),
      api: (origin) => _DirectoryApi(origin, onTests: () => integrationTests++),
      hostedUrl: () async => devInstanceUrl,
    );
    await model.load();
    model.target!.token = 't';
    model.portraits.remove(_unit);
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    expect(model.discovered, containsAll([_unit, _dc]));
    for (final section in ['Уведомления', 'Панели']) {
      final button = tester.widget<TextButton>(
        find.ancestor(
          of: find.text(section),
          matching: find.byType(TextButton),
        ),
      );
      expect(button.onPressed, isNotNull);
    }

    await tester.tap(find.text('Федерация'));
    await tester.pumpAndSettle();
    final unitCard = find.byKey(const ValueKey('open:$_unit'));
    final dcCard = find.byKey(const ValueKey('open:$_dc'));
    expect(unitCard, findsOneWidget);
    expect(dcCard, findsOneWidget);
    final unitRow = find.byKey(const ValueKey('network-row:$_unit'));
    final dcRow = find.byKey(const ValueKey('network-row:$_dc'));
    expect(tester.getSize(unitRow), tester.getSize(dcRow));
    expect(
      tester.widget<Semantics>(unitCard).properties.label,
      contains('Ожидает'),
    );
    expect(find.text('Фильтры'), findsOneWidget);
    expect(find.byKey(const ValueKey('network-column:users')), findsOneWidget);
    expect(find.text('Настройки поиска'), findsNothing);
    final createBounds = tester.getRect(
      find.widgetWithText(CatalogButton, 'Добавить инстанс'),
    );
    expect(createBounds.right, closeTo(1400 - 28, 1));

    model.target!.role = 'Admin';
    model.notifyListeners();
    await tester.pump();
    await expectLater(model.runIntegrationTests(), throwsStateError);
    expect(integrationTests, 0);
    await tester.tap(find.text('Фильтры'));
    await tester.pumpAndSettle();
    for (final (label, selected) in [
      ('Доверенный', true),
      ('Ожидает', true),
      ('Заблокирован', false),
    ]) {
      final chip = tester.widget<CatalogButton>(
        find.widgetWithText(CatalogButton, label),
      );
      expect(chip.selected, selected);
    }

    final search = find.byKey(const ValueKey('network-search'));
    final router = GoRouter.of(tester.element(search));
    expect(router.state.uri.toString(), '/peers/search');
    await tester.enterText(search, 'dcunit');
    await tester.pumpAndSettle();
    expect(unitCard, findsNothing);
    expect(dcCard, findsOneWidget);

    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    await tester.ensureVisible(unitCard);
    await tester.tap(unitCard);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Сделать избранным'), findsOneWidget);
    final usersDirectory = find.byKey(
      const ValueKey('instance-section-users-directory'),
    );
    expect(usersDirectory, findsNothing);
    expect(
      find.byKey(const ValueKey('instance-section-moderation')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('instance-section-peer-moderation')),
      findsNothing,
    );
    for (final action in ['Доверять', 'Блокировать', 'Удалить']) {
      expect(find.bySemanticsLabel(action), findsNothing);
    }
    await tester.tap(find.byKey(const ValueKey('workspace-back')));
    await tester.pumpAndSettle();

    model.target!
      ..role = 'Owner'
      ..userUuid = 'member-3';
    model.notifyListeners();
    await tester.pump();
    final current = find.byKey(const ValueKey('open:$devInstanceUrl'));
    await tester.ensureVisible(current);
    await tester.tap(current);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('instance-site')), findsOneWidget);
    expect(usersDirectory, findsOneWidget);
    expect(
      find.byKey(const ValueKey('instance-section-moderation')),
      findsOneWidget,
    );
    final settings = find.byKey(const ValueKey('instance-section-settings'));
    final operations = find.byKey(const ValueKey('instance-section-ops'));
    expect(settings, findsOneWidget);
    expect(operations, findsOneWidget);
    final lastLocation = router.state.uri;
    await tester.tap(usersDirectory);
    await tester.pumpAndSettle();
    expect(router.state.uri, lastLocation);
    final avatar = find.byKey(const ValueKey('instance-avatar'));
    expect(avatar, findsOneWidget);
    final picture = tester.getRect(avatar);
    final portrait = tester.getRect(
      find.byKey(const ValueKey('instance-portrait')),
    );
    expect(picture.top - portrait.top, picture.left - portrait.left);
    expect(picture.top - portrait.top, portrait.right - picture.right);
    final memberSearch = find.byKey(const ValueKey('member-search'));
    expect(memberSearch, findsOneWidget);
    for (final (id, login, label, tone) in [
      ('member-1', 'operator', 'Пользователь', WorkspaceStatusTone.success),
      ('member-2', 'administrator', 'Админ', WorkspaceStatusTone.pending),
      ('member-3', 'instance-owner', 'Владелец', WorkspaceStatusTone.error),
    ]) {
      final row = find.byKey(ValueKey('user:$id'));
      final role = find.descendant(
        of: row,
        matching: find.widgetWithText(WorkspaceStatusText, label),
      );
      final loginText = find.descendant(of: row, matching: find.text(login));
      expect(tester.widget<Text>(loginText).style?.color, Colors.white);
      expect(tester.widget<WorkspaceStatusText>(role).tone, tone);
      final status = find.descendant(
        of: row,
        matching: find.widgetWithText(WorkspaceStatusText, 'Активный'),
      );
      expect(
        tester.widget<WorkspaceStatusText>(status).tone,
        WorkspaceStatusTone.success,
      );
      expect(
        find.descendant(of: row, matching: find.byType(WorkspaceStatus)),
        findsNothing,
      );
    }
    final ownRow = find.byKey(const ValueKey('user:member-3'));
    expect(tester.widget<BrowserTabTarget>(ownRow).location, isNull);
    await tester.ensureVisible(ownRow);
    await tester.tap(ownRow);
    await tester.pumpAndSettle();
    expect(router.state.uri, lastLocation);
    expect(memberSearch, findsOneWidget);
    expect(find.byKey(const ValueKey('instance-back-to-users')), findsNothing);
    final desktopSize = tester.view.physicalSize;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(memberSearch).dy,
      closeTo(tester.getCenter(find.bySemanticsLabel('Фильтры')).dy, 1),
    );
    expect(
      tester.getCenter(find.bySemanticsLabel('Фильтры')).dy,
      closeTo(tester.getCenter(find.byType(CatalogPagination)).dy, 1),
    );
    tester.view.physicalSize = desktopSize;
    await tester.pumpAndSettle();
    final scrollbar = tester.getRect(
      find.byKey(const ValueKey('instance-content-scrollbar')),
    );
    expect(
      scrollbar.right -
          tester
              .getRect(find.byKey(const ValueKey('instance-users-table')))
              .right,
      greaterThanOrEqualTo(28),
    );
    await tester.enterText(memberSearch, 'operator');
    await tester.pumpAndSettle(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('user:member-2')), findsNothing);
    expect(find.byKey(const ValueKey('user:member-3')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('user:member-1')));
    await tester.pumpAndSettle();
    expect(router.state.uri, lastLocation);
    expect(find.byKey(const ValueKey('instance-avatar')), findsOneWidget);
    expect(find.text('operator'), findsOneWidget);
    expect(find.text('Назначить админом'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('instance-back-to-users')));
    await tester.pumpAndSettle();
    expect(memberSearch, findsOneWidget);
    await tester.tap(operations);
    await tester.pumpAndSettle();
    expect(find.text('Команды инстанса'), findsOneWidget);
    expect(settings, findsOneWidget);
    for (final command in [
      'Перезапуск',
      'Тесты',
      'Опросить соседей',
      'Обновить все аппараты',
    ]) {
      expect(find.text(command), findsOneWidget);
    }
    expect(find.text('Добавить инстанс'), findsNothing);
    final restart = find.widgetWithText(CatalogButton, 'Перезапустить');
    expect(tester.widget<CatalogButton>(restart).primary, isTrue);
    expect(tester.widget<CatalogButton>(restart).danger, isTrue);
    expect(find.text('Пройдены'), findsNothing);
    expect(find.text('Команда отправлена'), findsNothing);

    final runTests = find.bySemanticsLabel('Запустить: Тесты');
    await tester.ensureVisible(runTests);
    await tester.tap(runTests);
    await tester.pumpAndSettle();
    final submitted = find.widgetWithText(
      WorkspaceStatusText,
      'Команда отправлена',
    );
    expect(integrationTests, 1);
    expect(submitted, findsOneWidget);
    expect(
      tester.getTopLeft(submitted).dy,
      greaterThan(tester.getBottomLeft(restart).dy),
    );
    expect(find.text('Пройдены'), findsNothing);

    final overview = find.byKey(const ValueKey('instance-section-overview'));
    await tester.ensureVisible(overview);
    await tester.tap(overview);
    await tester.pumpAndSettle();
    final remove = find.widgetWithText(CatalogButton, 'Убрать из избранного');
    expect(tester.widget<CatalogButton>(remove).primary, isTrue);
    expect(tester.widget<CatalogButton>(remove).danger, isTrue);
    expect(
      tester.getCenter(remove).dy,
      tester.getCenter(find.byKey(const ValueKey('workspace-back'))).dy,
    );
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(model.target, isNull);
    final make = find.widgetWithText(CatalogButton, 'Сделать избранным');
    expect(tester.widget<CatalogButton>(make).primary, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('member links open the same user details and actions', (
    tester,
  ) async {
    final model = AppModel(
      store: _sessions([devInstanceUrl]),
      api: (origin) => _DirectoryApi(origin, role: 'Owner'),
      hostedUrl: () async => devInstanceUrl,
    );
    addTearDown(model.dispose);
    await model.load();
    model.target!
      ..token = 'session'
      ..role = 'Owner';
    await tester.pumpWidget(
      AppScope(model: model, child: const PepeunitApp(background: false)),
    );
    await tester.pumpAndSettle();

    final search = find.byKey(const ValueKey('network-search'));
    final router = GoRouter.of(tester.element(search));
    router.push('/peers/users/member?uuid=member-1');
    await tester.pumpAndSettle();
    expect(find.text('operator'), findsOneWidget);
    expect(
      find.widgetWithText(WorkspaceStatusText, 'Активный'),
      findsOneWidget,
    );
    final grant = find.widgetWithText(CatalogButton, 'Назначить админом');
    expect(tester.widget<CatalogButton>(grant).hint, 'grant');
    await tester.tap(grant);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(WorkspaceStatusText, 'Админ'), findsOneWidget);
    expect(find.widgetWithText(CatalogButton, 'Снять админа'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('workspace-back')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/peers/search');
    expect(tester.takeException(), isNull);
  });
}

class _DirectoryApi extends PepeunitApi {
  _DirectoryApi(super.origin, {this.onTests, this.role = 'User'});

  final String role;

  @override
  Future<DirectoryUser> user(String token, String uuid) async =>
      DirectoryUser.fromJson({'role': role, 'uuid': uuid});

  final VoidCallback? onTests;

  @override
  Future<void> integrationTests(String token) async => onTests?.call();

  @override
  Future<InstanceOverviewResources> publicInstanceResources({
    String? token,
  }) async => InstanceOverviewResources(
    rangeStart: DateTime.utc(2026, 12, 6),
    rangeEnd: DateTime.utc(2026, 12, 13),
    instanceLoad: const [],
    deviceActivity: const [],
  );

  static const _member = DirectoryUser(
    uuid: 'member-1',
    role: 'User',
    status: 'Active',
    publicKey: 'AQIDBA==',
    login: 'operator',
  );
  static const _admins = [
    DirectoryUser(
      uuid: 'member-2',
      role: 'Admin',
      status: 'Active',
      publicKey: 'AQIDBA==',
      login: 'administrator',
    ),
    DirectoryUser(
      uuid: 'member-3',
      role: 'Owner',
      status: 'Active',
      publicKey: 'AQIDBA==',
      login: 'instance-owner',
    ),
  ];

  @override
  Future<({int count, List<DirectoryUser> users})> directoryUsers({
    required String token,
    required int offset,
    required int limit,
    required String search,
    required List<String> roles,
    required List<String> statuses,
    required String order,
  }) async {
    final users = [_member, ..._admins].where(
      (user) =>
          user.login!.contains(search.toLowerCase()) &&
          roles.contains(user.role) &&
          statuses.contains(user.status),
    );
    return (
      count: users.length,
      users: users.skip(offset).take(limit).toList(),
    );
  }

  @override
  Future<DirectoryUser> readDirectoryUser(String token, String uuid) async =>
      _member;

  @override
  Future<DirectoryUser> grantAdmin(String token, String uuid) async =>
      DirectoryUser(
        uuid: uuid,
        role: 'Admin',
        status: _member.status,
        publicKey: _member.publicKey,
        login: _member.login,
      );

  @override
  Future<InstancePortrait> portrait(String token) async {
    return InstancePortrait(
      url: '$origin$instancePath',
      version: '1.6.0',
      testsStatus: 'Success',
      telegram: origin == 'https://unit.pepeunit.com',
      federation: true,
      users: 4,
      units: 9,
      repos: 2,
    );
  }

  @override
  Future<({int total, List<String> items})> peerUrls({
    required int offset,
    required int limit,
  }) async {
    const urls = [_unit, _dc];
    return (total: urls.length, items: urls.skip(offset).take(limit).toList());
  }

  @override
  Future<({int total, List<PeerHead> items})> peers({
    required int offset,
    required int limit,
  }) async {
    if (offset > 0) return (total: 1, items: const <PeerHead>[]);
    return (
      total: 1,
      items: const [PeerHead(uuid: 'peer-1', url: _unit, trust: 'Pending')],
    );
  }
}

class _QuietApi extends _DirectoryApi {
  _QuietApi() : super('https://devunit.pepeunit.com');

  var portraits = 0;
  final created = <String>[];

  @override
  Future<InstancePortrait> portrait(String token) async {
    portraits++;
    return super.portrait(token);
  }

  @override
  Future<void> createPeer(String token, String url) async {
    created.add(url);
  }

  @override
  Future<({int total, List<PeerHead> items})> moderationPeerPage(
    String token, {
    required int offset,
    int? limit,
  }) => peers(offset: offset, limit: limit ?? 100);

  @override
  Future<DirectoryUser> user(String token, String uuid) async {
    return DirectoryUser.fromJson({'role': 'Owner', 'uuid': uuid});
  }
}

class _SessionApi extends PepeunitApi {
  _SessionApi() : super('https://example.test');

  var registered = false;
  var challenges = 0;

  @override
  Future<String> challenge(String hashPublicKey) async {
    challenges++;
    if (challenges == 1) throw ApiException(422, '{"error_code":933100}');
    return 'challenge';
  }

  @override
  Future<void> register(String publicKeyBase64) async {
    registered = true;
  }

  @override
  Future<String> auth(String challengeToken, String signatureBase64) async {
    final payload = base64Url.encode(utf8.encode('{"uuid":"user-1"}'));
    return 'h.$payload.s';
  }

  @override
  Future<DirectoryUser> user(String token, String uuid) async {
    return DirectoryUser.fromJson({'role': 'User', 'uuid': uuid});
  }
}
