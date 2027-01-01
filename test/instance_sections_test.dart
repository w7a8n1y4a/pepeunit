import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/network/instance_sections.dart';

void main() {
  test('the menu and direct section requests share the same role access', () {
    const overview = InstanceSection.overview;
    const users = InstanceSection.users;
    const commands = InstanceSection.commands;
    const dashboard = InstanceSection.dashboard;
    const moderation = InstanceSection.moderation;
    const settings = InstanceSection.settings;
    for (final (signedIn, staff, owner, menu) in const [
      (false, false, false, [overview]),
      (true, false, false, [overview, users]),
      (true, true, false, [overview, users, commands, dashboard, moderation]),
      (
        true,
        true,
        true,
        [overview, users, commands, dashboard, moderation, settings],
      ),
    ]) {
      for (final section in InstanceSection.values) {
        final selection = selectInstanceSection(
          section.id,
          signedIn: signedIn,
          staff: staff,
          owner: owner,
          canModeratePeer: false,
        );
        expect(selection.menu, menu);
        expect(
          selection.active,
          menu.contains(section)
              ? section
              : section == settings && staff
              ? commands
              : overview,
          reason:
              '${section.id} for signedIn=$signedIn staff=$staff owner=$owner',
        );
      }
    }
  });

  test('settings and resource links keep their owner pages under the correct section', () {
    InstanceSectionSelection open(
      String requested, {
      bool owner = true,
      bool billingSupported = true,
    }) => selectInstanceSection(
      requested,
      signedIn: true,
      staff: true,
      owner: owner,
      canModeratePeer: false,
      billingSupported: billingSupported,
    );

    expect(open('settings').settingsCategory, 'instance');
    final settings = open('datapipe-basic');
    expect(settings.active, InstanceSection.settings);
    expect(settings.settingsCategory, 'datapipe-basic');
    final resources = open('resources');
    expect(resources.active, InstanceSection.dashboard);
    expect(resources.resourceHistory, isTrue);
    expect(resources.settingsCategory, isNull);
    final limits = open('resource-limits');
    expect(limits.active, InstanceSection.billing);
    expect(limits.resourceHistory, isFalse);
    expect(limits.settingsCategory, isNull);
    expect(open('billing').active, limits.active);
    expect(limits.menu.sublist(limits.menu.length - 2), [
      InstanceSection.settings,
      InstanceSection.billing,
    ]);
    expect(limits.monetizationTabs, MonetizationTab.values);
    expect(open('billing-wallet').active, InstanceSection.billing);
    expect(
      open('billing-wallet', owner: false).active,
      InstanceSection.overview,
    );
    expect(
      open('billing-wallet', billingSupported: false).active,
      InstanceSection.overview,
    );
    expect(open('calibration').active, InstanceSection.billing);
    expect(open('billing-history').active, InstanceSection.billing);
    final adminBilling = open('billing', owner: false);
    expect(adminBilling.active, InstanceSection.billing);
    expect(adminBilling.monetizationTabs, [
      MonetizationTab.calibration,
      MonetizationTab.history,
    ]);
    final legacy = open('resource-limits', billingSupported: false);
    expect(legacy.active, InstanceSection.dashboard);
    expect(legacy.settingsCategory, 'resource-limits');
    expect(legacy.menu, isNot(contains(InstanceSection.billing)));
    expect(
      open('billing', billingSupported: false).active,
      InstanceSection.overview,
    );

    for (final request in ['datapipe-basic', 'resources', 'resource-limits']) {
      final admin = open(request, owner: false);
      expect(admin.active, InstanceSection.overview);
      expect(admin.resourceHistory, isFalse);
      expect(admin.settingsCategory, isNull);
    }
    expect(open('icon').active, InstanceSection.overview);
    expect(open('dashboard-history').active, InstanceSection.overview);
  });

  test(
    'history remains accessible without DataPipe only to signed-in staff',
    () {
      InstanceSectionSelection open(bool signedIn, bool staff) =>
          selectInstanceSection(
            'billing-history',
            signedIn: signedIn,
            staff: staff,
            owner: false,
            canModeratePeer: false,
            billingSupported: true,
            dataPipeEnabled: false,
          );
      expect(open(true, true).active, InstanceSection.billing);
      expect(open(true, true).monetizationTabs, [MonetizationTab.history]);
      for (final result in [open(true, false), open(false, true)]) {
        expect(result.active, InstanceSection.overview);
        expect(result.monetizationTabs, isEmpty);
      }
    },
  );

  test(
    'peer moderation replaces the moderation menu entry for the peer route',
    () {
      InstanceSectionSelection peer({required bool current}) =>
          selectInstanceSection(
            'peer-moderation',
            signedIn: current,
            staff: current,
            owner: false,
            canModeratePeer: true,
          );

      final remote = peer(current: false);
      expect(remote.menu, [
        InstanceSection.overview,
        InstanceSection.peerModeration,
      ]);
      expect(remote.active, InstanceSection.peerModeration);

      final local = peer(current: true);
      expect(local.menu, [
        InstanceSection.overview,
        InstanceSection.users,
        InstanceSection.commands,
        InstanceSection.dashboard,
        InstanceSection.peerModeration,
      ]);
      expect(local.active, InstanceSection.peerModeration);
    },
  );
}
