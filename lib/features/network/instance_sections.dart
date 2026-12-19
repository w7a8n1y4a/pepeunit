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
  settings('settings', 'Настройки', 'Settings', 'actions/settings.svg');

  const InstanceSection(this.id, this._ru, this._en, this._icon);

  final String id;
  final String _ru;
  final String _en;
  final String _icon;

  String label(String language) => localized(language, _ru, _en);
  String get icon => 'assets/icons/$_icon';

  String get hint => switch (this) {
    dashboard || moderation => id,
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
}) {
  final available = [
    InstanceSection.overview,
    if (signedIn) InstanceSection.users,
    if (staff) ...[
      InstanceSection.commands,
      InstanceSection.dashboard,
      InstanceSection.moderation,
    ],
    if (canModeratePeer) InstanceSection.peerModeration,
    if (owner) InstanceSection.settings,
  ];
  final settings = available.contains(InstanceSection.settings);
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
