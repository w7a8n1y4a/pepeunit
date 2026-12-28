import '../locale/languages.dart';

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

  /// Names of the path parameters: `uuid` and `io` for `/units/:uuid/io/:io`.
  List<String> get params => [
    for (final match in RegExp(r':(\w+)').allMatches(screenPath))
      match.group(1)!,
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
  ScreenNode(
    '/people#profile-tab-overview',
    ScreenKind.cell,
    'Обзор',
    'Overview',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-tab-identity',
    ScreenKind.cell,
    'Настройки',
    'Settings',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-tab-sync',
    ScreenKind.cell,
    'Обмен профилем',
    'Profile sync',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-tab-transfer',
    ScreenKind.cell,
    'Перенос аккаунта',
    'Account transfer',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-copy-hash',
    ScreenKind.cell,
    'Скопировать хэш',
    'Copy hash',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-refresh',
    ScreenKind.cell,
    'Обновить статистику',
    'Refresh statistics',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-avatar',
    ScreenKind.cell,
    'Загрузить аватар',
    'Upload avatar',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-login',
    ScreenKind.cell,
    'Логин',
    'Login',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-save',
    ScreenKind.cell,
    'Сохранить настройки',
    'Save settings',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-reset',
    ScreenKind.cell,
    'Сбросить правки логина',
    'Reset login changes',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-send',
    ScreenKind.cell,
    'Отправить профиль',
    'Send profile',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-receive',
    ScreenKind.cell,
    'Загрузить профиль',
    'Load profile',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-summaries',
    ScreenKind.cell,
    'Ежедневные сводки',
    'Daily summaries',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-time',
    ScreenKind.cell,
    'Время UTC',
    'UTC time',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-data-pipe',
    ScreenKind.cell,
    'DataPipe',
    'DataPipe',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-telegram',
    ScreenKind.cell,
    'Дублировать в Telegram',
    'Send a copy to Telegram',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-language',
    ScreenKind.cell,
    'Язык интерфейса',
    'Interface language',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-time-zone',
    ScreenKind.cell,
    'Часовой пояс',
    'Time zone',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#profile-shortcut',
    ScreenKind.cell,
    'Сочетание для открытия аппаратов',
    'Shortcut to open Units',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#key',
    ScreenKind.cell,
    'Скачать ключ',
    'Download key',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#export-account',
    ScreenKind.cell,
    'Скачать архив',
    'Export archive',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#choose-archive',
    ScreenKind.cell,
    'Выбрать архив',
    'Choose archive',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#import-account',
    ScreenKind.cell,
    'Импортировать аккаунт',
    'Import account',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#cancel-import',
    ScreenKind.cell,
    'Отменить выбор архива',
    'Clear archive selection',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people#signout',
    ScreenKind.cell,
    'Выход',
    'Sign out',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode('/people#login', ScreenKind.cell, 'Вход', 'Sign in'),
  ScreenNode(
    '/people#registration',
    ScreenKind.cell,
    'Регистрация',
    'Registration',
  ),
  ScreenNode('/people/login', ScreenKind.form, 'Вход', 'Sign in', open: true),
  ScreenNode(
    '/people/login#load',
    ScreenKind.cell,
    'Загрузка ключа',
    'Load key',
  ),
  ScreenNode(
    '/people/register',
    ScreenKind.form,
    'Регистрация',
    'Registration',
    open: true,
  ),
  ScreenNode(
    '/people/register#generate',
    ScreenKind.cell,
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
  ScreenNode(
    '/people/settings#icon',
    ScreenKind.cell,
    'Загрузить аватар',
    'Upload avatar',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people/settings#login',
    ScreenKind.cell,
    'Изменить логин',
    'Change login',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people/settings#sync',
    ScreenKind.cell,
    'Отправить в избранный',
    'Send to favorite',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people/settings#pull',
    ScreenKind.cell,
    'Вытянуть из избранного',
    'Pull from favorite',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/people/settings#parameters',
    ScreenKind.cell,
    'Приложение',
    'Application',
  ),
  ScreenNode(
    '/people/settings#desktop',
    ScreenKind.cell,
    'Хоткеи',
    'Shortcuts',
  ),
  ScreenNode(
    '/people/settings/desktop',
    ScreenKind.form,
    'Хоткеи',
    'Shortcuts',
  ),
  ScreenNode(
    '/people/settings/desktop#hotkey',
    ScreenKind.cell,
    'Открыть аппараты',
    'Open units',
  ),
  ScreenNode(
    '/people/settings/desktop#save',
    ScreenKind.cell,
    'Сохранить',
    'Save',
  ),
  ScreenNode(
    '/people/settings/alerts',
    ScreenKind.form,
    'Уведомления',
    'Alerts',
    open: true,
  ),
  ScreenNode(
    '/people/settings/alerts#scheduled',
    ScreenKind.cell,
    'Сводки',
    'Summaries',
  ),
  ScreenNode(
    '/people/settings/alerts#time',
    ScreenKind.cell,
    'Время UTC',
    'UTC time',
  ),
  ScreenNode(
    '/people/settings/alerts#pipe',
    ScreenKind.cell,
    'DataPipe',
    'DataPipe',
  ),
  ScreenNode(
    '/people/settings/alerts#telegram',
    ScreenKind.cell,
    'Телеграм',
    'Telegram',
  ),
  ScreenNode(
    '/units',
    ScreenKind.menu,
    'Аппараты',
    'Units',
    open: true,
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/units/search',
    ScreenKind.search,
    'Поиск аппаратов',
    'Unit search',
    open: true,
  ),
  ScreenNode(
    '/units/search#refresh-unit-overview',
    ScreenKind.cell,
    'Обновить сводку',
    'Refresh overview',
  ),
  ScreenNode(
    '/units/new',
    ScreenKind.form,
    'Новый аппарат',
    'New unit',
    open: true,
  ),
  ScreenNode('/units/new#name', ScreenKind.cell, 'Имя', 'Name'),
  ScreenNode(
    '/units/new#repo',
    ScreenKind.cell,
    'Выбрать репозиторий',
    'Select repository',
  ),
  ScreenNode('/units/new#branch', ScreenKind.cell, 'Ветка', 'Branch'),
  ScreenNode(
    '/units/new#versions',
    ScreenKind.cell,
    'Выбрать версию',
    'Choose version',
  ),
  ScreenNode(
    '/units/new#asset',
    ScreenKind.cell,
    'Выбрать файл релиза',
    'Choose release asset',
  ),
  ScreenNode(
    '/units/new#visibility',
    ScreenKind.cell,
    'Видимость',
    'Visibility',
  ),
  ScreenNode(
    '/units/new#create',
    ScreenKind.cell,
    'Создать',
    'Create',
    tone: 'add',
  ),
  ScreenNode(
    '/units/new/repo',
    ScreenKind.pick,
    'Репозиторий',
    'Repository',
    tone: 'registry',
  ),
  ScreenNode('/units/new/branch', ScreenKind.pick, 'Ветка', 'Branch'),
  ScreenNode('/units/new/versions', ScreenKind.pick, 'Версии', 'Versions'),
  ScreenNode('/units/new/updates', ScreenKind.form, 'Обновления', 'Updates'),
  ScreenNode(
    '/units/new/updates#auto',
    ScreenKind.cell,
    'Автообновление',
    'Auto update',
  ),
  ScreenNode(
    '/units/new/updates#versions',
    ScreenKind.cell,
    'Версии',
    'Versions',
  ),
  ScreenNode(
    '/units/new/updates#asset',
    ScreenKind.cell,
    'Файл релиза',
    'Release asset',
  ),
  ScreenNode(
    '/units/new/asset',
    ScreenKind.pick,
    'Файл релиза',
    'Release asset',
  ),
  ScreenNode('/units/:uuid', ScreenKind.menu, 'Аппарат', 'Unit'),
  ScreenNode('/units/:uuid#overview', ScreenKind.cell, 'Обзор', 'Overview'),
  ScreenNode(
    '/units/:uuid#update-firmware',
    ScreenKind.cell,
    'Обновить до последнего тега',
    'Update to latest tag',
    need: ScreenNeed.creator,
    tone: 'add',
  ),
  ScreenNode(
    '/units/:uuid#create-dashboard',
    ScreenKind.cell,
    'Создать панель',
    'Create dashboard',
    need: ScreenNeed.creator,
    tone: 'dashboards',
  ),
  ScreenNode(
    '/units/:uuid#installation',
    ScreenKind.cell,
    'Установка',
    'Installation',
    need: ScreenNeed.creator,
    tone: 'add',
  ),
  ScreenNode(
    '/units/:uuid#env',
    ScreenKind.cell,
    'Переменные окружения',
    'Environment variables',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#nodes',
    ScreenKind.cell,
    'Входы и выходы',
    'Inputs and outputs',
  ),
  ScreenNode(
    '/units/:uuid#commands',
    ScreenKind.cell,
    'Команды',
    'Commands',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#command-update',
    ScreenKind.cell,
    'Обновить до выбранного тега',
    'Update to selected tag',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#command-reset',
    ScreenKind.cell,
    'Перезапустить аппарат',
    'Restart unit',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#command-log-sync',
    ScreenKind.cell,
    'Синхронизировать логи',
    'Sync logs',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#command-env-update',
    ScreenKind.cell,
    'Обновить окружение',
    'Update environment',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#command-io-topics-update',
    ScreenKind.cell,
    'Обновить топики',
    'Update topics',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#settings',
    ScreenKind.cell,
    'Настройки',
    'Settings',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#access',
    ScreenKind.cell,
    'Доступы',
    'Access',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#logs',
    ScreenKind.cell,
    'Логи',
    'Logs',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#state',
    ScreenKind.cell,
    'Хранилище',
    'Storage',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#delete',
    ScreenKind.cell,
    'Удалить аппарат',
    'Delete unit',
    need: ScreenNeed.creator,
    tone: 'danger',
  ),
  ScreenNode(
    '/units/:uuid#upload-override',
    ScreenKind.cell,
    'Загрузить разовый .env',
    'Upload one-time .env',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#send-override',
    ScreenKind.cell,
    'Выдать окружение по EnvUpdate',
    'Request environment update',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#cancel-override',
    ScreenKind.cell,
    'Отменить выдачу .env',
    'Cancel .env delivery',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#files-env',
    ScreenKind.cell,
    'Скачать окружение',
    'Download environment',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#files-topics',
    ScreenKind.cell,
    'Скачать топики MQTT',
    'Download MQTT topics',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#files-asset',
    ScreenKind.cell,
    'Скачать файл релиза',
    'Download release asset',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid#card',
    ScreenKind.cell,
    'Карточка аппарата',
    'Unit card',
  ),
  ScreenNode(
    '/units/:uuid#repo',
    ScreenKind.cell,
    'Родительский репозиторий',
    'Parent repository',
    tone: 'registry',
  ),
  ScreenNode(
    '/units/:uuid/settings',
    ScreenKind.form,
    'Настройки',
    'Settings',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/settings#avatar',
    ScreenKind.cell,
    'Загрузить аватар',
    'Upload avatar',
  ),
  ScreenNode('/units/:uuid/settings#name', ScreenKind.cell, 'Имя', 'Name'),
  ScreenNode(
    '/units/:uuid/settings#unit-name-save',
    ScreenKind.cell,
    'Сохранить имя',
    'Save name',
    tone: 'add',
  ),
  ScreenNode(
    '/units/:uuid/settings#visibility',
    ScreenKind.cell,
    'Видимость',
    'Visibility',
  ),
  ScreenNode(
    '/units/:uuid/settings#save',
    ScreenKind.cell,
    'Сохранить параметры обновления',
    'Save update settings',
    tone: 'add',
  ),
  ScreenNode(
    '/units/:uuid/work',
    ScreenKind.menu,
    'Управление',
    'Control',
    need: ScreenNeed.creator,
  ),
  ScreenNode('/units/:uuid/work#logs', ScreenKind.cell, 'Логи', 'Logs'),
  ScreenNode('/units/:uuid/work#state', ScreenKind.cell, 'Состояние', 'State'),
  ScreenNode(
    '/units/:uuid/work/files',
    ScreenKind.menu,
    'Ссылка на установку',
    'Installation shortcut',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/installation',
    ScreenKind.menu,
    'Установка',
    'Installation',
    need: ScreenNeed.creator,
    tone: 'add',
  ),
  ScreenNode(
    '/units/:uuid/commands',
    ScreenKind.menu,
    'Команды',
    'Commands',
    need: ScreenNeed.creator,
  ),
  ScreenNode('/units/:uuid/work/delete', ScreenKind.form, 'Удаление', 'Delete'),
  ScreenNode(
    '/units/:uuid/work/delete#confirm',
    ScreenKind.cell,
    'Удалить аппарат',
    'Delete unit',
    tone: 'danger',
  ),
  ScreenNode(
    '/units/:uuid/access',
    ScreenKind.list,
    'Доступ',
    'Access',
    tone: 'access',
    need: ScreenNeed.creator,
  ),
  ScreenNode('/units/:uuid/access#add', ScreenKind.cell, 'Добавить', 'Add'),
  ScreenNode(
    '/units/:uuid/io',
    ScreenKind.list,
    'Входы и выходы',
    'Inputs and outputs',
    tone: 'io',
  ),
  ScreenNode(
    '/units/:uuid#topic-datapipe',
    ScreenKind.cell,
    'Настроить DataPipe топика',
    'Configure topic DataPipe',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io',
    ScreenKind.menu,
    'Вход или выход',
    'Input or output',
  ),
  ScreenNode('/units/:uuid/io/:io#card', ScreenKind.cell, 'Топик', 'Topic'),
  ScreenNode('/units/:uuid/io/:io#value', ScreenKind.cell, 'Значение', 'Value'),
  ScreenNode(
    '/units/:uuid/io/:io#typing',
    ScreenKind.cell,
    'Типизация',
    'Type',
  ),
  ScreenNode(
    '/units/:uuid/io/:io#send',
    ScreenKind.cell,
    'Отправка сообщения',
    'Send message',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/units/:uuid/io/:io#editor',
    ScreenKind.cell,
    'Редактировать YAML',
    'Edit YAML',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/settings',
    ScreenKind.form,
    'Настройки',
    'Settings',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/settings#visibility',
    ScreenKind.cell,
    'Видимость',
    'Visibility',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/settings#rewrite',
    ScreenKind.cell,
    'Перезаписываемый',
    'Rewritable',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/settings#save',
    ScreenKind.cell,
    'Сохранить',
    'Save',
    tone: 'add',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/links',
    ScreenKind.list,
    'Связи',
    'Links',
    tone: 'link',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe',
    ScreenKind.form,
    'Пайп',
    'Pipe',
    tone: 'pipe',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe#flag',
    ScreenKind.cell,
    'DataPipe',
    'DataPipe',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe#editor',
    ScreenKind.cell,
    'Редактор',
    'Editor',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe/editor',
    ScreenKind.form,
    'Редактор DataPipe',
    'DataPipe editor',
    tone: 'pipe',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe/editor#button-pipe-file',
    ScreenKind.cell,
    'Файл YAML',
    'YAML file',
  ),
  ScreenNode(
    '/units/:uuid/io/:io#button-pipe-file',
    ScreenKind.cell,
    'Файл YAML',
    'YAML file',
    tone: 'pipe',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe/editor#button-pipe-suggest',
    ScreenKind.cell,
    'Подсказки DataPipe',
    'DataPipe suggestions',
  ),
  ScreenNode(
    '/units/:uuid/io/:io#button-pipe-suggest',
    ScreenKind.cell,
    'Подсказки DataPipe',
    'DataPipe suggestions',
    tone: 'pipe',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe/editor#button-pipe-examples',
    ScreenKind.cell,
    'Скопировать пример DataPipe',
    'Copy DataPipe example',
  ),
  ScreenNode(
    '/units/:uuid/io/:io#button-pipe-examples',
    ScreenKind.cell,
    'Скопировать пример DataPipe',
    'Copy DataPipe example',
    tone: 'pipe',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe#data',
    ScreenKind.cell,
    'Данные',
    'Data',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe#import',
    ScreenKind.cell,
    'Импорт',
    'Import',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe#export',
    ScreenKind.cell,
    'Экспорт',
    'Export',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/pipe#clear',
    ScreenKind.cell,
    'Удалить все данные',
    'Delete all data',
    tone: 'danger',
  ),
  ScreenNode(
    '/units/:uuid/io/:io/access',
    ScreenKind.list,
    'Доступ',
    'Access',
    tone: 'access',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/units/:uuid/io/:io/access#add',
    ScreenKind.cell,
    'Добавить',
    'Add',
  ),
  ScreenNode('/units/pick', ScreenKind.pick, 'Выбор аппарата', 'Pick a unit'),
  ScreenNode(
    '/units/pick-user',
    ScreenKind.pick,
    'Выбор пользователя',
    'Pick a user',
    tone: 'people',
  ),
  ScreenNode(
    '/units/outputs',
    ScreenKind.pick,
    'Выбор выхода',
    'Pick an output',
    tone: 'io',
  ),
  ScreenNode(
    '/units/access/kind',
    ScreenKind.pick,
    'Вид доступа',
    'Access kind',
    tone: 'access',
  ),
  ScreenNode(
    '/units/access/kind#user',
    ScreenKind.cell,
    'Пользователь',
    'User',
    tone: 'people',
  ),
  ScreenNode(
    '/units/access/kind#unit',
    ScreenKind.cell,
    'Аппарат',
    'Unit',
    tone: 'units',
  ),
  ScreenNode(
    '/units/pipe/:uuid/data',
    ScreenKind.list,
    'Данные DataPipe',
    'DataPipe data',
    tone: 'pipe',
  ),
  ScreenNode(
    '/units/pipe/:uuid/data#filter',
    ScreenKind.cell,
    'Политика хранения',
    'Storage policy',
  ),
  ScreenNode(
    '/units/pipe/:uuid/data#row',
    ScreenKind.cell,
    'Значение DataPipe',
    'DataPipe value',
  ),
  ScreenNode(
    '/links',
    ScreenKind.list,
    'Связи',
    'Links',
    open: true,
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/links#topic-link-add',
    ScreenKind.cell,
    'Создать связь',
    'Create link',
  ),
  ScreenNode(
    '/links#links-list',
    ScreenKind.cell,
    'Список связей',
    'Link list',
  ),
  ScreenNode(
    '/links#link-direction',
    ScreenKind.cell,
    'Направление связи',
    'Link direction',
  ),
  ScreenNode(
    '/links#link-instance',
    ScreenKind.cell,
    'Выбор инстанса',
    'Choose instance',
  ),
  ScreenNode(
    '/links#link-change-end',
    ScreenKind.cell,
    'Изменить топик',
    'Change topic',
  ),
  ScreenNode(
    '/links#io-link-mine',
    ScreenKind.cell,
    'Мои аппараты',
    'My devices',
  ),
  ScreenNode('/links#catalog-filters', ScreenKind.cell, 'Фильтры', 'Filters'),
  ScreenNode('/links#link-type', ScreenKind.cell, 'Тип связи', 'Link type'),
  ScreenNode('/links#links-refresh', ScreenKind.cell, 'Обновить', 'Refresh'),
  ScreenNode(
    '/links#link-resolve',
    ScreenKind.cell,
    'Запросить имена',
    'Look up names',
  ),
  ScreenNode('/links#link-topic', ScreenKind.cell, 'Топик', 'Topic'),
  ScreenNode(
    '/links#clear-topic',
    ScreenKind.cell,
    'Сбросить фильтр',
    'Clear filter',
  ),
  ScreenNode('/links#view-contract', ScreenKind.cell, 'Контракт', 'Contract'),
  ScreenNode(
    '/links#accept-link',
    ScreenKind.cell,
    'Принять предложение',
    'Accept proposal',
  ),
  ScreenNode(
    '/links#resend-link',
    ScreenKind.cell,
    'Повторить отправку',
    'Resend',
  ),
  ScreenNode(
    '/links#topic-link-remove',
    ScreenKind.cell,
    'Удалить связь',
    'Remove link',
  ),
  ScreenNode('/peers', ScreenKind.menu, 'Федерация', 'Federation', open: true),
  ScreenNode(
    '/peers/search',
    ScreenKind.search,
    'Поиск узлов',
    'Peer search',
    open: true,
  ),
  ScreenNode(
    '/peers/search#catalog-create',
    ScreenKind.cell,
    'Добавить инстанс',
    'Add instance',
    tone: 'add',
  ),
  ScreenNode(
    '/peers/search#open',
    ScreenKind.cell,
    'Открыть карточку',
    'Open card',
  ),
  ScreenNode(
    '/peers/search#refresh-overview',
    ScreenKind.cell,
    'Обновить сводку',
    'Refresh overview',
    need: ScreenNeed.target,
  ),
  ScreenNode(
    '/peers/search#moderation',
    ScreenKind.cell,
    'Модерация',
    'Moderation',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/add',
    ScreenKind.form,
    'Добавить узел',
    'Add a peer',
    open: true,
  ),
  ScreenNode(
    '/peers/add#url',
    ScreenKind.cell,
    'Домен инстанса',
    'Instance domain',
  ),
  ScreenNode(
    '/peers/add#confirm',
    ScreenKind.cell,
    'Подтвердить',
    'Confirm',
    tone: 'add',
  ),
  ScreenNode(
    '/peers/track',
    ScreenKind.form,
    'Отслеживать',
    'Track',
    open: true,
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/peers/track#url',
    ScreenKind.cell,
    'Домен инстанса',
    'Instance domain',
  ),
  ScreenNode(
    '/peers/track#confirm',
    ScreenKind.cell,
    'Подтвердить',
    'Confirm',
    tone: 'add',
  ),
  ScreenNode(
    '/peers/view/:uuid',
    ScreenKind.card,
    'Инстанс федерации',
    'Federation instance',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/peers/view/:uuid#peer-overview',
    ScreenKind.cell,
    'Обзор',
    'Overview',
  ),
  ScreenNode(
    '/peers/view/:uuid#moderation-refresh',
    ScreenKind.cell,
    'Обновить',
    'Refresh',
  ),
  ScreenNode(
    '/peers/view/:uuid#manage-peer',
    ScreenKind.cell,
    'Управление',
    'Management',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/view/:uuid#confirm-peer',
    ScreenKind.cell,
    'Подтверждение',
    'Confirmation',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/peers/view/:uuid#open-peer-url',
    ScreenKind.cell,
    'Открыть по адресу',
    'Open by address',
  ),
  ScreenNode(
    '/peers/view/:uuid#peer-users',
    ScreenKind.cell,
    'Пользователи',
    'Users',
  ),
  ScreenNode(
    '/peers/view/:uuid#peer-units',
    ScreenKind.cell,
    'Аппараты',
    'Units',
  ),
  ScreenNode('/peers/view/:uuid#peer-input', ScreenKind.cell, 'Вход', 'Input'),
  ScreenNode(
    '/peers/view/:uuid#clear-owner',
    ScreenKind.cell,
    'Сбросить владельца',
    'Clear owner',
  ),
  ScreenNode(
    '/peers/view/:uuid#topic-filter',
    ScreenKind.cell,
    'Найти топик',
    'Find topic',
  ),
  ScreenNode(
    '/peers/search#federation-peer',
    ScreenKind.cell,
    'Пир',
    'Peer',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode('/links#sign-contract', ScreenKind.cell, 'Подписать', 'Sign'),
  ScreenNode('/peers/instance', ScreenKind.card, 'Экземпляр', 'Instance'),
  ScreenNode(
    '/peers/instance#identity',
    ScreenKind.cell,
    'Войти в аккаунт',
    'Sign in',
  ),
  ScreenNode(
    '/peers/instance#metrics',
    ScreenKind.cell,
    'Обзор инстанса',
    'Instance overview',
  ),
  ScreenNode(
    '/peers/instance#instance-site',
    ScreenKind.cell,
    'Открыть инстанс',
    'Open instance',
  ),
  ScreenNode(
    '/peers/instance#button-copy',
    ScreenKind.cell,
    'Скопировать адрес',
    'Copy address',
  ),
  ScreenNode(
    '/peers/instance#instance-avatar',
    ScreenKind.cell,
    'Загрузить аватар',
    'Upload avatar',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/peers/instance#settings',
    ScreenKind.cell,
    'Настройки',
    'Settings',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/peers/instance#ops',
    ScreenKind.cell,
    'Команды инстанса',
    'Instance commands',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#dashboard',
    ScreenKind.cell,
    'Панель мониторинга',
    'Dashboard',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#users',
    ScreenKind.cell,
    'Пользователи инстанса',
    'Instance users',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/peers/instance#target',
    ScreenKind.cell,
    'Сделать избранным',
    'Make favorite',
    tone: 'add',
  ),
  ScreenNode(
    '/peers/instance#clear',
    ScreenKind.cell,
    'Убрать из избранного',
    'Remove from favorites',
    tone: 'danger',
  ),
  ScreenNode(
    '/peers/instance#telegram',
    ScreenKind.cell,
    'Телеграм',
    'Telegram',
    tone: 'add',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/peers/instance#moderation',
    ScreenKind.cell,
    'Модерация',
    'Moderation',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#moderation-add',
    ScreenKind.cell,
    'Добавить инстанс',
    'Add instance',
    tone: 'add',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/peers/instance#moderation-refresh',
    ScreenKind.cell,
    'Обновить список',
    'Refresh list',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#moderation-peer',
    ScreenKind.cell,
    'Соседний инстанс',
    'Peer instance',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#peer',
    ScreenKind.cell,
    'Модерация',
    'Moderation',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#trust',
    ScreenKind.cell,
    'Доверять',
    'Trust',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#block',
    ScreenKind.cell,
    'Блокировать',
    'Block',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#scan',
    ScreenKind.cell,
    'Опросить',
    'Scan',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/instance#delete',
    ScreenKind.cell,
    'Удалить',
    'Delete',
    tone: 'danger',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/users',
    ScreenKind.search,
    'Пользователи',
    'Users',
    open: true,
    need: ScreenNeed.signedIn,
  ),
  ScreenNode('/peers/users/member', ScreenKind.card, 'Пользователь', 'User'),
  ScreenNode('/peers/users/member#card', ScreenKind.cell, 'Карточка', 'Card'),
  ScreenNode(
    '/peers/users/member#grant',
    ScreenKind.cell,
    'Сделать админом',
    'Grant admin',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/peers/users/member#revoke',
    ScreenKind.cell,
    'Снять админа',
    'Revoke admin',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/peers/users/member#block',
    ScreenKind.cell,
    'Заблокировать',
    'Block',
    tone: 'danger',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/users/member#unblock',
    ScreenKind.cell,
    'Разблокировать',
    'Unblock',
    need: ScreenNeed.staff,
  ),
  ScreenNode(
    '/peers/tune',
    ScreenKind.menu,
    'Управление',
    'Management',
    open: true,
    need: ScreenNeed.owner,
  ),
  ScreenNode('/peers/tune#resources', ScreenKind.cell, 'Ресурсы', 'Resources'),
  ScreenNode(
    '/peers/tune/resources',
    ScreenKind.card,
    'Ресурсы инстанса',
    'Instance resources',
    open: true,
  ),
  ScreenNode(
    '/peers/tune/resources#limits',
    ScreenKind.cell,
    'Настроить лимиты',
    'Edit limits',
  ),
  ScreenNode(
    '/peers/tune/:category',
    ScreenKind.menu,
    'Настройки и команды',
    'Settings and commands',
  ),
  ScreenNode(
    '/peers/tune/:category#instance',
    ScreenKind.cell,
    'Инстанс',
    'Instance',
  ),
  ScreenNode('/peers/tune/:category#mqtt', ScreenKind.cell, 'MQTT', 'MQTT'),
  ScreenNode(
    '/peers/tune/:category#rest',
    ScreenKind.cell,
    'Лимиты REST',
    'REST limits',
  ),
  ScreenNode(
    '/peers/tune/:category#datapipe',
    ScreenKind.cell,
    'DataPipe',
    'DataPipe',
  ),
  ScreenNode(
    '/peers/tune/:category#notifications',
    ScreenKind.cell,
    'Уведомления',
    'Notifications',
  ),
  ScreenNode(
    '/peers/tune/:category#telegram',
    ScreenKind.cell,
    'Телеграм бот',
    'Telegram Bot',
  ),
  ScreenNode(
    '/peers/tune/:category#icon',
    ScreenKind.cell,
    'Загрузить аватар',
    'Upload avatar',
  ),
  ScreenNode('/peers/tune/:category#tests', ScreenKind.cell, 'Тесты', 'Tests'),
  ScreenNode(
    '/peers/tune/:category#scan-all',
    ScreenKind.cell,
    'Опросить соседей',
    'Poll neighbors',
  ),
  ScreenNode(
    '/peers/tune/:category#update-repos',
    ScreenKind.cell,
    'Обновить репозитории',
    'Update repositories',
  ),
  ScreenNode(
    '/peers/tune/:category#update-units',
    ScreenKind.cell,
    'Обновить все',
    'Update all',
  ),
  ScreenNode(
    '/peers/tune/:category#reboot',
    ScreenKind.cell,
    'Перезапуск',
    'Reboot',
    tone: 'danger',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_grpc_timeout',
    ScreenKind.cell,
    'Таймаут gRPC',
    'gRPC timeout',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_unit_io_ttl',
    ScreenKind.cell,
    'Срок жизни сообщений',
    'Message lifetime',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_ntp_tolerance',
    ScreenKind.cell,
    'Допуск NTP',
    'NTP tolerance',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_federation_publication_interval',
    ScreenKind.cell,
    'Интервал публикации',
    'Publication interval',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_pg_size_limit',
    ScreenKind.cell,
    'Лимит PostgreSQL',
    'PostgreSQL limit',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_cc_size_limit',
    ScreenKind.cell,
    'Лимит ClickHouse',
    'ClickHouse limit',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_network_speed_limit',
    ScreenKind.cell,
    'Лимит скорости',
    'Bandwidth limit',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_network_monthly_traffic_limit',
    ScreenKind.cell,
    'Месячный лимит трафика',
    'Monthly traffic limit',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_network_traffic_reset_day',
    ScreenKind.cell,
    'День сброса трафика',
    'Traffic reset day',
  ),
  ScreenNode(
    '/peers/tune/:category#field:pu_instance_network_interfaces',
    ScreenKind.cell,
    'Сетевые интерфейсы',
    'Network interfaces',
  ),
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
  ScreenNode('/registry/new#url', ScreenKind.cell, 'Ссылка', 'Link'),
  ScreenNode(
    '/registry/new#platform',
    ScreenKind.cell,
    'Платформа',
    'Platform',
  ),
  ScreenNode('/registry/new#access', ScreenKind.cell, 'Доступ', 'Access'),
  ScreenNode(
    '/registry/new#create',
    ScreenKind.cell,
    'Добавить',
    'Add',
    tone: 'add',
  ),
  ScreenNode(
    '/registry/new/credentials',
    ScreenKind.form,
    'Доступ',
    'Credentials',
  ),
  ScreenNode('/registry/new/credentials#name', ScreenKind.cell, 'Имя', 'Name'),
  ScreenNode(
    '/registry/new/credentials#token',
    ScreenKind.cell,
    'Токен',
    'Token',
  ),
  ScreenNode(
    '/registry/repo/:uuid',
    ScreenKind.card,
    'Репозиторий',
    'Repository',
  ),
  ScreenNode(
    '/registry/repo/:uuid#block-creation',
    ScreenKind.cell,
    'Запрет создания аппаратов',
    'Block unit creation',
    need: ScreenNeed.staff,
  ),
  ScreenNode('/registry/repo/:uuid#card', ScreenKind.cell, 'Карточка', 'Card'),
  ScreenNode(
    '/registry/repo/:uuid#repository-link',
    ScreenKind.cell,
    'Открыть в Git',
    'Open in Git',
  ),
  ScreenNode(
    '/registry/repo/:uuid#summary',
    ScreenKind.cell,
    'Сводка',
    'Summary',
  ),
  ScreenNode(
    '/registry/repo/:uuid#credentials',
    ScreenKind.cell,
    'Учётные данные',
    'Credentials',
  ),
  ScreenNode(
    '/registry/repo/:uuid#unit',
    ScreenKind.cell,
    'Создать аппарат',
    'Create unit',
    tone: 'add',
  ),
  ScreenNode(
    '/registry/repo/:uuid#sync',
    ScreenKind.cell,
    'Синхронизировать',
    'Synchronize',
    need: ScreenNeed.creator,
  ),
  ScreenNode(
    '/registry/repo/:uuid#delete',
    ScreenKind.cell,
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
  ScreenNode(
    '/registry/repo/:uuid/credentials#name',
    ScreenKind.cell,
    'Имя',
    'Name',
  ),
  ScreenNode(
    '/registry/repo/:uuid/credentials#token',
    ScreenKind.cell,
    'Токен',
    'Token',
  ),
  ScreenNode(
    '/registry/repo/:uuid#versions',
    ScreenKind.cell,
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
  ScreenNode(
    '/dashboards/search#dashboard-import',
    ScreenKind.cell,
    'Импорт дашборда',
    'Import dashboard',
  ),
  ScreenNode(
    '/dashboards/new',
    ScreenKind.form,
    'Новая панель',
    'New dashboard',
    open: true,
  ),
  ScreenNode('/dashboards/new#name', ScreenKind.cell, 'Имя', 'Name'),
  ScreenNode(
    '/dashboards/new#create',
    ScreenKind.cell,
    'Создать панель',
    'Create dashboard',
    tone: 'add',
  ),
  ScreenNode('/dashboards/:uuid', ScreenKind.menu, 'Панель', 'Dashboard'),
  ScreenNode(
    '/dashboards/:uuid#add-tile',
    ScreenKind.cell,
    'Добавить плитку',
    'Add tile',
    tone: 'add',
  ),
  ScreenNode(
    '/dashboards/:uuid#dashboard-source-pipe',
    ScreenKind.cell,
    'Открыть DataPipe',
    'Open DataPipe',
  ),
  ScreenNode(
    '/dashboards/:uuid#edit-layout',
    ScreenKind.cell,
    'Редактировать',
    'Edit',
  ),
  ScreenNode(
    '/dashboards/:uuid#save-layout',
    ScreenKind.cell,
    'Сохранить',
    'Save',
  ),
  ScreenNode('/dashboards/:uuid#card', ScreenKind.cell, 'Обновить', 'Refresh'),
  ScreenNode(
    '/dashboards/:uuid#dashboard-period',
    ScreenKind.cell,
    'Период',
    'Time range',
  ),
  ScreenNode(
    '/dashboards/:uuid#dashboard-refresh-interval',
    ScreenKind.cell,
    'Интервал обновления',
    'Refresh interval',
  ),
  ScreenNode(
    '/dashboards/:uuid#dashboard-center',
    ScreenKind.cell,
    'К центру',
    'Go to center',
  ),
  ScreenNode(
    '/dashboards/:uuid#dashboard-zoom-out',
    ScreenKind.cell,
    'Уменьшить',
    'Zoom out',
  ),
  ScreenNode(
    '/dashboards/:uuid#dashboard-zoom-in',
    ScreenKind.cell,
    'Увеличить',
    'Zoom in',
  ),
  ScreenNode(
    '/dashboards/:uuid#fit-charts',
    ScreenKind.cell,
    'Вписать графики в экран',
    'Fit charts to screen',
  ),
  ScreenNode(
    '/dashboards/:uuid#dashboard-fullscreen',
    ScreenKind.cell,
    'На весь экран',
    'Fullscreen',
  ),
  ScreenNode(
    '/dashboards/:uuid#dashboard-actions',
    ScreenKind.cell,
    'Настройки дашборда',
    'Dashboard settings',
  ),
  ScreenNode(
    '/dashboards/:uuid#delete',
    ScreenKind.cell,
    'Удалить дашборд',
    'Delete dashboard',
    tone: 'danger',
  ),
  ScreenNode('/dashboards/:uuid/delete', ScreenKind.form, 'Удаление', 'Delete'),
  ScreenNode(
    '/dashboards/:uuid/delete#confirm',
    ScreenKind.cell,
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
  ScreenNode(
    '/alerts#settings',
    ScreenKind.cell,
    'Настройки уведомлений',
    'Alert settings',
  ),
  ScreenNode(
    '/alerts#notification-device',
    ScreenKind.cell,
    'Открыть аппарат',
    'Open device',
  ),
  ScreenNode('/alerts#notification-links', ScreenKind.cell, 'Связи', 'Links'),
  ScreenNode(
    '/alerts#review-instance',
    ScreenKind.cell,
    'Проверить инстанс',
    'Review instance',
    need: ScreenNeed.owner,
  ),
  ScreenNode('/alerts/types', ScreenKind.list, 'Типы', 'Types', open: true),
  ScreenNode(
    '/alerts/types#type:InstanceResourceLimit',
    ScreenKind.cell,
    'Лимит ресурсов',
    'Resource limit',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/alerts/types#type:FederationKeyMismatch',
    ScreenKind.cell,
    'Ключ инстанса изменился',
    'Instance key changed',
    need: ScreenNeed.owner,
  ),
  ScreenNode(
    '/alerts/types#type:FederationLink',
    ScreenKind.cell,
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
  ScreenNode(
    '/library/about#version',
    ScreenKind.cell,
    'Версия клиента',
    'Client version',
  ),
  ScreenNode(
    '/library/about#updates',
    ScreenKind.cell,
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
  ScreenNode('/library/about#android', ScreenKind.cell, 'Android', 'Android'),
  ScreenNode('/library/about#ios', ScreenKind.cell, 'iOS', 'iOS'),
  ScreenNode('/library/about#linux', ScreenKind.cell, 'Linux', 'Linux'),
  ScreenNode('/library/about#macos', ScreenKind.cell, 'macOS', 'macOS'),
  ScreenNode('/library/about#windows', ScreenKind.cell, 'Windows', 'Windows'),
  ScreenNode(
    '/library/about/social',
    ScreenKind.list,
    'Соцсети',
    'Social',
    open: true,
  ),
  ScreenNode('/library/about#discord', ScreenKind.cell, 'Discord', 'Discord'),
  ScreenNode('/library/about#github', ScreenKind.cell, 'GitHub', 'GitHub'),
  ScreenNode('/library/about#gitlab', ScreenKind.cell, 'GitLab', 'GitLab'),
  ScreenNode(
    '/library/about#telegram',
    ScreenKind.cell,
    'Telegram',
    'Telegram',
  ),
  ScreenNode('/library/about#youtube', ScreenKind.cell, 'YouTube', 'YouTube'),
  ScreenNode(
    '/library/about/support',
    ScreenKind.menu,
    'Поддержка',
    'Support',
    open: true,
  ),
  ScreenNode('/library/about#bitcoin', ScreenKind.cell, 'Bitcoin', 'Bitcoin'),
  ScreenNode(
    '/library/about#ethereum',
    ScreenKind.cell,
    'Ethereum',
    'Ethereum',
  ),
  ScreenNode(
    '/library/about#rules',
    ScreenKind.cell,
    'Правила расходов',
    'Spending rules',
  ),
  ScreenNode(
    '/library/about#report',
    ScreenKind.cell,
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
  ScreenNode(
    '/library/tools#readme',
    ScreenKind.cell,
    'Генератор README',
    'README generator',
    need: ScreenNeed.signedIn,
  ),
  ScreenNode(
    '/library/tools#validate',
    ScreenKind.cell,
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
  ScreenNode(
    '/library/docs#doc-find',
    ScreenKind.cell,
    'Найти в статье',
    'Find in the article',
  ),
  ScreenNode(
    '/library/docs#docs-home',
    ScreenKind.cell,
    'В федерацию',
    'Back to Federation',
  ),
  ScreenNode(
    '/library/docs#doc-copy-title',
    ScreenKind.cell,
    'Скопировать ссылку на статью',
    'Copy article link',
  ),
  ScreenNode(
    '/library/docs#doc-heading',
    ScreenKind.cell,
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
  ScreenNode('/search#search-filter', ScreenKind.cell, 'Фильтр', 'Filter'),
  ScreenNode('/search#search-clear', ScreenKind.cell, 'Очистить', 'Clear'),
  ScreenNode('/search#search-result', ScreenKind.cell, 'Результат', 'Result'),
  ScreenNode('/search#search-retry', ScreenKind.cell, 'Повторить', 'Retry'),
];

/// The tree over [screenTree]: who is above a row, who is below it.
///
/// The parent of a screen is the longest shorter address that is a screen
/// too, and the home screen above the sections. This is how the router nests
/// its routes, and a test checks that it stays so. The parent of a cell is the
/// screen it stands on.
class ScreenMap {
  ScreenMap(this.nodes) {
    for (final node in nodes) {
      _byPath[node.path] = node;
    }
    for (final node in nodes) {
      final parent = parentPath(node.path);
      if (parent == null) continue;
      (_children[parent] ??= []).add(node);
    }
  }

  final List<ScreenNode> nodes;
  final _byPath = <String, ScreenNode>{};
  final _children = <String, List<ScreenNode>>{};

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

  /// The tone of [path]: its own, or the nearest one above it. Null is the
  /// color of the section.
  String? toneOf(String path) {
    String? at = path;
    while (at != null) {
      final tone = _byPath[at]?.tone;
      if (tone != null) return tone;
      at = parentPath(at);
    }
    return null;
  }

  /// What [path] asks: its own, or the nearest one above it.
  ScreenNeed needOf(String path) {
    String? at = path;
    while (at != null) {
      final need = _byPath[at]?.need;
      if (need != null) return need;
      at = parentPath(at);
    }
    return ScreenNeed.open;
  }
}

final screenMap = ScreenMap(screenTree);
