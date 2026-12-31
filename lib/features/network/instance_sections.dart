import '../../instances/settings_catalog.dart';
import '../../locale/languages.dart';

enum InstanceSection {
  overview('overview', 'Обзор', 'Overview', 'objects/instance.svg'),
  users(
    'users-directory',
    'Пользователи инстанса',
    'Instance users',
    'objects/users.svg',
  ),
  commands('ops', 'Команды', 'Commands', 'objects/terminal.svg'),
  dashboard(
    'dashboard',
    'Панель мониторинга',
    'Dashboard',
    'sections/panel.svg',
  ),
  moderation('moderation', 'Модерация', 'Moderation', 'actions/admin.svg'),
  peerModeration(
    'peer-moderation',
    'Модерация',
    'Moderation',
    'actions/admin.svg',
  ),
  announcements(
    'announcements',
    'Оповещения',
    'Announcements',
    'sections/notifications.svg',
  ),
  settings('settings', 'Настройки', 'Settings', 'actions/settings.svg'),
  billing(
    'billing',
    'Лимиты и монетизация',
    'Limits and billing',
    'objects/wallet.svg',
  ),
  calibration(
    'calibration',
    'Калибровка',
    'Calibration',
    'objects/calibration.svg',
  );

  const InstanceSection(this.id, this._ru, this._en, this._icon);

  final String id;
  final String _ru;
  final String _en;
  final String _icon;

  String label(String language) => localized(language, _ru, _en);
  String get icon => 'assets/icons/$_icon';

  String get hint => switch (this) {
    dashboard || moderation || billing || calibration => id,
    peerModeration => 'peer',
    _ => 'instance-sections',
  };
}

typedef InstanceSectionSelection = ({
  List<InstanceSection> menu,
  InstanceSection active,
  String? settingsCategory,
  bool resourceHistory,
});

InstanceSectionSelection selectInstanceSection(
  String requested, {
  required bool signedIn,
  required bool owner,
  required bool staff,
  required bool canModeratePeer,
  bool federationDisabled = false,
  bool billingSupported = false,
  bool dataPipeEnabled = true,
}) {
  final available = [
    InstanceSection.overview,
    if (signedIn) InstanceSection.users,
    if (staff) ...[
      InstanceSection.commands,
      InstanceSection.dashboard,
      if (!federationDisabled) InstanceSection.moderation,
    ],
    if (canModeratePeer && !federationDisabled) InstanceSection.peerModeration,
    if (owner && billingSupported) InstanceSection.announcements,
    if (owner) InstanceSection.settings,
    if (owner && billingSupported) InstanceSection.billing,
    if (signedIn && staff && billingSupported && dataPipeEnabled)
      InstanceSection.calibration,
  ];
  final settings = available.contains(InstanceSection.settings);
  if (requested == 'resource-limits' && billingSupported) {
    requested = InstanceSection.billing.id;
  }
  final category = settings
      ? settingCategory(requested == 'settings' ? 'instance' : requested)?.id
      : null;
  final history = settings && requested == 'resources';
  final sectionId = switch (requested) {
    'icon' => InstanceSection.overview.id,
    'settings' when !settings => InstanceSection.commands.id,
    _ when history || category == 'resource-limits' =>
      InstanceSection.dashboard.id,
    _ when category != null => InstanceSection.settings.id,
    _ => requested,
  };
  final active = available.firstWhere(
    (section) => section.id == sectionId,
    orElse: () => InstanceSection.overview,
  );
  return (
    menu: canModeratePeer
        ? available
              .where((section) => section != InstanceSection.moderation)
              .toList()
        : available,
    active: active,
    settingsCategory: active == InstanceSection.overview ? null : category,
    resourceHistory: active == InstanceSection.dashboard && history,
  );
}
