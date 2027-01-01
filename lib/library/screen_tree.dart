import '../locale/languages.dart';

part 'federation_screens.dart';
part 'unit_screens.dart';

/// What a screen is for, or `cell` for a cell that lives on a screen and has
/// no route of its own: a button, a field, a switch, a panel it opens.
enum ScreenKind { menu, search, list, form, card, pick, text, cell }

/// Who may use a screen or a cell, from the least to the most.
enum ScreenNeed { open, target, signedIn, creator, staff, owner }

/// One screen of the client, a route pattern of `lib/main.dart`, or one cell
/// of a screen: the address of the screen, `#`, and the id of the cell.
///
/// [open] is true when the screen opens from its address alone. A screen that
/// needs a chosen record, a value from the screen before it, or that hands a
/// choice back to its opener is not. A cell is never opened: it acts.
///
/// [tone] names the color the screen or cell wears when it is not the color
/// of its section (the color of the cells of that screen in the app), and
/// [need] the least access it asks. What a row leaves empty it takes from the
/// screen above it.
class ScreenNode {
  const ScreenNode(
    this.path,
    this.kind,
    this.ru,
    this.en, {
    this.open = false,
    this.tone,
    this.need,
  });

  const ScreenNode.cell(this.path, this.ru, this.en, {this.need, this.tone})
    : kind = ScreenKind.cell,
      open = false;

  final String path;
  final ScreenKind kind;
  final String ru;
  final String en;
  final bool open;
  final String? tone;
  final ScreenNeed? need;

  bool get isCell => kind == ScreenKind.cell;

  String title(String language) => localized(language, ru, en);

  /// The address of the screen: for a cell, the one it stands on.
  String get screenPath {
    final at = path.indexOf('#');
    return at < 0 ? path : path.substring(0, at);
  }

  /// The home menu section that holds the screen. Empty for the home screen.
  String get section {
    final parts = screenPath.split('/').where((part) => part.isNotEmpty);
    return parts.isEmpty ? '' : parts.first;
  }

  static final _parameter = RegExp(r':(\w+)');

  /// Parameter names in route order, such as uuid and io.
  List<String> get params => [
    for (final match in _parameter.allMatches(screenPath)) match.group(1)!,
  ];
}

const screenRoot = '/';

/// Every screen of the router and every cell on them, a parent before its
/// children. A new route in `lib/main.dart` gets its row here in the same
/// change, and a new cell gets its row under its screen: a test compares the
/// screens with the router, parents included.
const screenTree = <ScreenNode>[
  ScreenNode('/', ScreenKind.list, 'Федерация', 'Federation', open: true),
  ScreenNode(
    '/background-only',
    ScreenKind.card,
    'Только фон',
    'Background only',
    open: true,
  ),
  ScreenNode('/people', ScreenKind.form, 'Аккаунт', 'Account', open: true),
  ScreenNode.cell(
    '/people#profile-tab-overview',
    'Обзор',
    'Overview',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-tab-identity',
    'Настройки',
    'Settings',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-tab-balance',
    'Кошелёк',
    'Wallet',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-tab-balance',
    'Баланс',
    'Balance',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-tab-manage',
    'Управление кошельком',
    'Manage wallet',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-tab-limit',
    'Суточный лимит',
    'Daily limit',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-tab-calculator',
    'Калькулятор расходов',
    'Cost calculator',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-tab-chart',
    'График расходов',
    'Spending chart',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-tab-history',
    'История операций',
    'Transaction history',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-refresh',
    'Обновить баланс',
    'Refresh balance',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-change',
    'Сменить кошелёк',
    'Change wallet',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#wallet-deposit',
    'Пополнить',
    'Deposit',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-tab-sync',
    'Обмен профилем',
    'Profile sync',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-tab-transfer',
    'Перенос аккаунта',
    'Account transfer',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-copy-hash',
    'Скопировать хэш',
    'Copy hash',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-refresh',
    'Обновить статистику',
    'Refresh statistics',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-avatar',
    'Загрузить аватар',
    'Upload avatar',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-login',
    'Логин',
    'Login',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-save',
    'Сохранить настройки',
    'Save settings',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-reset',
    'Сбросить правки логина',
    'Reset login changes',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-send',
    'Отправить профиль',
    'Send profile',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-receive',
    'Загрузить профиль',
    'Load profile',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-summaries',
    'Ежедневные сводки',
    'Daily summaries',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-time',
    'Время UTC',
    'UTC time',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-data-pipe',
    'DataPipe',
    'DataPipe',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-telegram',
    'Дублировать в Telegram',
    'Send a copy to Telegram',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-language',
    'Язык интерфейса',
    'Interface language',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-time-zone',
    'Часовой пояс',
    'Time zone',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-billing-unit',
    'Отображение баланса',
    'Balance display',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-font',
    'Шрифт интерфейса',
    'Interface font',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#profile-shortcut',
    'Сочетание для открытия аппаратов',
    'Shortcut to open Units',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#key',
    'Скачать ключ',
    'Download key',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#export-account',
    'Скачать архив',
    'Export archive',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#choose-archive',
    'Выбрать архив',
    'Choose archive',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#import-account',
    'Импортировать аккаунт',
    'Import account',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#cancel-import',
    'Отменить выбор архива',
    'Clear archive selection',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people#signout',
    'Выход',
    'Sign out',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell('/people#login', 'Вход', 'Sign in'),
  ScreenNode.cell('/people#registration', 'Регистрация', 'Registration'),
  ScreenNode('/people/login', ScreenKind.form, 'Вход', 'Sign in', open: true),
  ScreenNode.cell('/people/login#load', 'Загрузка ключа', 'Load key'),
  ScreenNode(
    '/people/register',
    ScreenKind.form,
    'Регистрация',
    'Registration',
    open: true,
  ),
  ScreenNode.cell(
    '/people/register#generate',
    'Генерация ключа',
    'Generate key',
  ),
  ScreenNode(
    '/people/settings',
    ScreenKind.form,
    'Приложение',
    'Application',
    open: true,
  ),
  ScreenNode.cell(
    '/people/settings#icon',
    'Загрузить аватар',
    'Upload avatar',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people/settings#login',
    'Изменить логин',
    'Change login',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people/settings#sync',
    'Отправить в избранный',
    'Send to favorite',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/people/settings#pull',
    'Вытянуть из избранного',
    'Pull from favorite',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell('/people/settings#parameters', 'Приложение', 'Application'),
  ScreenNode.cell('/people/settings#desktop', 'Хоткеи', 'Shortcuts'),
  ScreenNode(
    '/people/settings/desktop',
    ScreenKind.form,
    'Хоткеи',
    'Shortcuts',
  ),
  ScreenNode.cell(
    '/people/settings/desktop#hotkey',
    'Открыть аппараты',
    'Open units',
  ),
  ScreenNode.cell('/people/settings/desktop#save', 'Сохранить', 'Save'),
  ScreenNode(
    '/people/settings/alerts',
    ScreenKind.form,
    'Уведомления',
    'Alerts',
    open: true,
  ),
  ScreenNode.cell('/people/settings/alerts#scheduled', 'Сводки', 'Summaries'),
  ScreenNode.cell('/people/settings/alerts#time', 'Время UTC', 'UTC time'),
  ScreenNode.cell('/people/settings/alerts#pipe', 'DataPipe', 'DataPipe'),
  ScreenNode.cell('/people/settings/alerts#telegram', 'Телеграм', 'Telegram'),
  ..._unitScreens,
  ..._federationScreens,
  ScreenNode(
    '/registry',
    ScreenKind.menu,
    'Репозитории',
    'Repositories',
    open: true,
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/registry/search',
    ScreenKind.search,
    'Поиск репозиториев',
    'Repository search',
    open: true,
  ),
  ScreenNode(
    '/registry/new',
    ScreenKind.form,
    'Новый репозиторий',
    'New repository',
    open: true,
  ),
  ScreenNode.cell('/registry/new#url', 'Ссылка', 'Link'),
  ScreenNode.cell('/registry/new#platform', 'Платформа', 'Platform'),
  ScreenNode.cell('/registry/new#access', 'Доступ', 'Access'),
  ScreenNode.cell('/registry/new#create', 'Добавить', 'Add', tone: 'add'),
  ScreenNode(
    '/registry/new/credentials',
    ScreenKind.form,
    'Доступ',
    'Credentials',
  ),
  ScreenNode.cell('/registry/new/credentials#name', 'Имя', 'Name'),
  ScreenNode.cell('/registry/new/credentials#token', 'Токен', 'Token'),
  ScreenNode(
    '/registry/repo/:uuid',
    ScreenKind.card,
    'Репозиторий',
    'Repository',
  ),
  ScreenNode.cell(
    '/registry/repo/:uuid#block-creation',
    'Запрет создания аппаратов',
    'Block unit creation',
    need: ScreenNeed.staff,
  ),
  ScreenNode.cell('/registry/repo/:uuid#card', 'Карточка', 'Card'),
  ScreenNode.cell(
    '/registry/repo/:uuid#repository-link',
    'Открыть в Git',
    'Open in Git',
  ),
  ScreenNode.cell('/registry/repo/:uuid#summary', 'Сводка', 'Summary'),
  ScreenNode.cell(
    '/registry/repo/:uuid#credentials',
    'Учётные данные',
    'Credentials',
  ),
  ScreenNode.cell(
    '/registry/repo/:uuid#unit',
    'Создать аппарат',
    'Create unit',
    tone: 'add',
  ),
  ScreenNode.cell(
    '/registry/repo/:uuid#sync',
    'Синхронизировать',
    'Synchronize',
    need: ScreenNeed.creator,
  ),
  ScreenNode.cell(
    '/registry/repo/:uuid#delete',
    'Удалить',
    'Delete',
    tone: 'danger',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/registry/repo/:uuid/credentials',
    ScreenKind.form,
    'Доступ',
    'Credentials',
    need: ScreenNeed.creator,
  ),
  ScreenNode.cell('/registry/repo/:uuid/credentials#name', 'Имя', 'Name'),
  ScreenNode.cell('/registry/repo/:uuid/credentials#token', 'Токен', 'Token'),
  ScreenNode.cell(
    '/registry/repo/:uuid#versions',
    'Версии',
    'Versions',
    tone: 'registry',
  ),
  ScreenNode(
    '/registry/repo/:uuid/versions',
    ScreenKind.list,
    'Версии',
    'Versions',
    tone: 'registry',
  ),
  ScreenNode(
    '/registry/repo/:uuid/branches',
    ScreenKind.list,
    'Ветки',
    'Branches',
  ),
  ScreenNode(
    '/dashboards',
    ScreenKind.menu,
    'Панели',
    'Dashboards',
    open: true,
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/dashboards/search',
    ScreenKind.search,
    'Поиск панелей',
    'Dashboard search',
    open: true,
  ),
  ScreenNode.cell(
    '/dashboards/search#dashboard-import',
    'Импорт дашборда',
    'Import dashboard',
  ),
  ScreenNode.cell(
    '/dashboards/search#dashboard-rename',
    'Переименовать дашборд',
    'Rename dashboard',
  ),
  ScreenNode(
    '/dashboards/new',
    ScreenKind.form,
    'Новая панель',
    'New dashboard',
    open: true,
  ),
  ScreenNode.cell('/dashboards/new#name', 'Имя', 'Name'),
  ScreenNode.cell(
    '/dashboards/new#create',
    'Создать панель',
    'Create dashboard',
    tone: 'add',
  ),
  ScreenNode('/dashboards/:uuid', ScreenKind.menu, 'Панель', 'Dashboard'),
  ScreenNode.cell(
    '/dashboards/:uuid#add-tile',
    'Добавить плитку',
    'Add tile',
    tone: 'add',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-source-pipe',
    'Открыть DataPipe',
    'Open DataPipe',
  ),
  ScreenNode.cell('/dashboards/:uuid#edit-layout', 'Редактировать', 'Edit'),
  ScreenNode.cell('/dashboards/:uuid#save-layout', 'Сохранить', 'Save'),
  ScreenNode.cell('/dashboards/:uuid#card', 'Обновить', 'Refresh'),
  ScreenNode.cell('/dashboards/:uuid#dashboard-period', 'Период', 'Time range'),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-refresh-interval',
    'Интервал обновления',
    'Refresh interval',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-center',
    'К центру',
    'Go to center',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-zoom-out',
    'Уменьшить',
    'Zoom out',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-zoom-in',
    'Увеличить',
    'Zoom in',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#fit-charts',
    'Вписать графики в экран',
    'Fit charts to screen',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-fullscreen',
    'На весь экран',
    'Fullscreen',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-actions',
    'Настройки дашборда',
    'Dashboard settings',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#dashboard-rename',
    'Переименовать дашборд',
    'Rename dashboard',
  ),
  ScreenNode.cell(
    '/dashboards/:uuid#delete',
    'Удалить дашборд',
    'Delete dashboard',
    tone: 'danger',
  ),
  ScreenNode('/dashboards/:uuid/delete', ScreenKind.form, 'Удаление', 'Delete'),
  ScreenNode.cell(
    '/dashboards/:uuid/delete#confirm',
    'Удалить панель',
    'Delete dashboard',
    tone: 'danger',
  ),
  ScreenNode(
    '/alerts',
    ScreenKind.search,
    'Уведомления',
    'Alerts',
    open: true,
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/alerts#settings',
    'Настройки уведомлений',
    'Alert settings',
  ),
  ScreenNode.cell(
    '/alerts#notification-device',
    'Открыть аппарат',
    'Open device',
  ),
  ScreenNode.cell(
    '/alerts#notification-repository',
    'Открыть репозиторий',
    'Open repository',
  ),
  ScreenNode.cell(
    '/alerts#federation-peer',
    'Открыть инстанс',
    'Open instance',
    need: ScreenNeed.staff,
  ),
  ScreenNode.cell('/alerts#notification-links', 'Связи', 'Links'),
  ScreenNode.cell(
    '/alerts#review-instance',
    'Проверить инстанс',
    'Review instance',
    need: ScreenNeed.owner,
  ),
  ScreenNode('/alerts/types', ScreenKind.list, 'Типы', 'Types', open: true),
  ScreenNode.cell(
    '/alerts/types#type:InstanceResourceLimit',
    'Лимит ресурсов',
    'Resource limit',
    need: ScreenNeed.owner,
  ),
  ScreenNode.cell(
    '/alerts/types#type:FederationKeyMismatch',
    'Ключ инстанса изменился',
    'Instance key changed',
    need: ScreenNeed.owner,
  ),
  ScreenNode.cell(
    '/alerts/types#type:FederationLink',
    'Связь UnitIO',
    'UnitIO link',
  ),
  ScreenNode('/library', ScreenKind.menu, 'Библиотека', 'Library', open: true),
  ScreenNode(
    '/library/about',
    ScreenKind.card,
    'О приложении',
    'About',
    open: true,
  ),
  ScreenNode.cell('/library/about#version', 'Версия клиента', 'Client version'),
  ScreenNode.cell(
    '/library/about#updates',
    'Проверить обновления',
    'Check updates',
  ),
  ScreenNode(
    '/library/about/apps',
    ScreenKind.list,
    'Приложения',
    'Native apps',
    open: true,
  ),
  ScreenNode.cell('/library/about#android', 'Android', 'Android'),
  ScreenNode.cell('/library/about#ios', 'iOS', 'iOS'),
  ScreenNode.cell('/library/about#linux', 'Linux', 'Linux'),
  ScreenNode.cell('/library/about#macos', 'macOS', 'macOS'),
  ScreenNode.cell('/library/about#windows', 'Windows', 'Windows'),
  ScreenNode(
    '/library/about/social',
    ScreenKind.list,
    'Соцсети',
    'Social',
    open: true,
  ),
  ScreenNode.cell('/library/about#discord', 'Discord', 'Discord'),
  ScreenNode.cell('/library/about#github', 'GitHub', 'GitHub'),
  ScreenNode.cell('/library/about#gitlab', 'GitLab', 'GitLab'),
  ScreenNode.cell('/library/about#telegram', 'Telegram', 'Telegram'),
  ScreenNode.cell('/library/about#youtube', 'YouTube', 'YouTube'),
  ScreenNode(
    '/library/about/support',
    ScreenKind.menu,
    'Поддержка',
    'Support',
    open: true,
  ),
  ScreenNode.cell('/library/about#bitcoin', 'Bitcoin', 'Bitcoin'),
  ScreenNode.cell('/library/about#ethereum', 'Ethereum', 'Ethereum'),
  ScreenNode.cell('/library/about#rules', 'Правила расходов', 'Spending rules'),
  ScreenNode.cell(
    '/library/about#report',
    'Скачать отчётность',
    'Download report',
  ),
  ScreenNode(
    '/library/tools',
    ScreenKind.menu,
    'Инструменты',
    'Tools',
    open: true,
    need: ScreenNeed.target,
  ),
  ScreenNode.cell(
    '/library/tools#readme',
    'Генератор README',
    'README generator',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode.cell(
    '/library/tools#validate',
    'Проверить манифест',
    'Validate manifest',
  ),
  ScreenNode(
    '/library/docs',
    ScreenKind.text,
    'Документация',
    'Documentation',
    open: true,
  ),
  ScreenNode.cell(
    '/library/docs#doc-find',
    'Найти в статье',
    'Find in the article',
  ),
  ScreenNode.cell(
    '/library/docs#docs-home',
    'В федерацию',
    'Back to Federation',
  ),
  ScreenNode.cell(
    '/library/docs#doc-copy-title',
    'Скопировать ссылку на статью',
    'Copy article link',
  ),
  ScreenNode.cell(
    '/library/docs#doc-heading',
    'Перейти к разделу статьи',
    'Jump to an article section',
  ),
  ScreenNode(
    '/search',
    ScreenKind.search,
    'Глобальный поиск',
    'Global search',
    open: true,
  ),
  ScreenNode.cell('/search#search-filter', 'Фильтр', 'Filter'),
  ScreenNode.cell('/search#search-clear', 'Очистить', 'Clear'),
  ScreenNode.cell('/search#search-result', 'Результат', 'Result'),
  ScreenNode.cell('/search#search-retry', 'Повторить', 'Retry'),
];

/// The tree over [screenTree]: who is above a row, who is below it.
///
/// The parent of a screen is the longest shorter address that is a screen
/// too, and the home screen above the sections. This is how the router nests
/// its routes, and a test checks that it stays so. The parent of a cell is the
/// screen it stands on.
class ScreenMap {
  ScreenMap(this.nodes);

  final List<ScreenNode> nodes;
  late final _byPath = {for (final node in nodes) node.path: node};
  late final _children = _indexChildren();

  Map<String, List<ScreenNode>> _indexChildren() {
    final children = <String, List<ScreenNode>>{};
    for (final node in nodes) {
      final parent = parentPath(node.path);
      if (parent != null) (children[parent] ??= []).add(node);
    }
    return children;
  }

  ScreenNode get root => _byPath[screenRoot]!;

  ScreenNode? node(String path) => _byPath[path];

  /// Address of the row above [path], or null for the home screen.
  String? parentPath(String path) {
    if (path == screenRoot) return null;
    final at = path.indexOf('#');
    if (at >= 0) return path.substring(0, at);
    final parts = path.split('/').where((part) => part.isNotEmpty).toList();
    while (parts.length > 1) {
      parts.removeLast();
      final upper = '/${parts.join('/')}';
      if (_byPath.containsKey(upper)) return upper;
    }
    return screenRoot;
  }

  List<ScreenNode> childrenOf(String path) => _children[path] ?? const [];

  /// From the home screen down to [path], both ends included.
  List<ScreenNode> trail(String path) {
    final found = <ScreenNode>[];
    String? at = _byPath.containsKey(path) ? path : null;
    while (at != null) {
      found.add(_byPath[at]!);
      at = parentPath(at);
    }
    return found.reversed.toList();
  }

  T? _inherited<T>(String path, T? Function(ScreenNode) read) {
    for (String? at = path; at != null; at = parentPath(at)) {
      final node = _byPath[at];
      if (node == null) continue;
      final value = read(node);
      if (value != null) return value;
    }
    return null;
  }

  String? toneOf(String path) => _inherited(path, (node) => node.tone);

  ScreenNeed needOf(String path) =>
      _inherited(path, (node) => node.need) ?? ScreenNeed.open;
}

final screenMap = ScreenMap(screenTree);
