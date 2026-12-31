import '../billing/amounts.dart';
import '../locale/languages.dart';

class SettingField {
  const SettingField(
    this.key, {
    required this.kind,
    this.titles = const {},
    this.min,
    this.max,
    this.options = const [],
    this.nullable = false,
    this.hint,
  });

  final String key;

  /// `bool`, `int`, `int64`, `number`, `text`, or `enum`.
  final String kind;
  final Map<String, String> titles;
  final num? min;
  final num? max;
  final List<String> options;
  final bool nullable;
  final String? hint;

  SizeUnit get _unit => key == 'pu_instance_network_monthly_traffic_limit'
      ? SizeUnit.gib
      : SizeUnit.mib;

  String label([String language = 'en']) {
    if (titles.isNotEmpty) return phrase(language, titles);
    return key.replaceFirst(RegExp(r'^pu_'), '').replaceAll('_', ' ');
  }

  String? rangeHint() {
    if (hint != null && hint!.isNotEmpty) return hint;
    if (min != null && max != null) return '$min..$max';
    return null;
  }

  String inputText(Object? stored) {
    final raw = '${stored ?? ''}';
    if (key == instanceNetworkInterfacesSetting && raw.isEmpty) return 'auto';
    if (kind == _int64 && raw.isNotEmpty) {
      return _unit.format(BigInt.parse(raw));
    }
    return raw;
  }

  Object? parseInput(String text, {Object? stored}) {
    if (key == instanceNetworkInterfacesSetting) {
      if (text.trim().toLowerCase() == 'auto') return '';
      return text.split(',').map((s) => s.trim()).join(',');
    }
    if (kind == _int64) {
      // Preserve every byte when a rounded legacy limit is left unchanged.
      final bytes =
          stored != null &&
              text.trim().replaceAll(',', '.') == inputText(stored)
          ? BigInt.parse('$stored')
          : _unit.parse(text);
      if (bytes == null || bytes < BigInt.one || bytes > _int64Max) return null;
      return bytes;
    }
    return parseSetting(this, text);
  }

  String? inputIssue(String text, String language, {Object? stored}) {
    if (kind != _int64) return settingIssue(this, text, language);
    if (parseInput(text, stored: stored) != null) return null;
    if (_unit == SizeUnit.gib) {
      return localized(
        language,
        'Укажите положительный лимит меньше 8 589 934 592 ГиБ.',
        'Enter a positive limit below 8,589,934,592 GiB.',
      );
    }
    return localized(
      language,
      'Укажите положительный лимит меньше 8 796 093 022 208 МиБ.',
      'Enter a positive limit below 8,796,093,022,208 MiB.',
    );
  }

  String? inputHelp(String language) => switch (key) {
    registrationFlag => localized(
      language,
      'Существующие аккаунты сохраняют доступ.',
      'Existing accounts can still sign in.',
    ),
    instanceNetworkInterfacesSetting => localized(
      language,
      'Пример: eth0,eth1',
      'Example: eth0,eth1',
    ),
    _ => rangeHint(),
  };
}

class SettingCategory {
  const SettingCategory({
    required this.id,
    required this.titles,
    this.fields = const [],
    this.links = const [],
    this.icon = 'assets/icons/actions/settings.svg',
    this.requires = const [],
    this.flagRequiredFields = const {},
  });

  final String id;
  final Map<String, String> titles;

  /// Input cells on this screen. Empty when the screen only opens other screens.
  final List<SettingField> fields;

  /// Screens this menu opens, after [fields].
  final List<String> links;
  final String icon;

  /// Flag keys that must be true before this screen can be opened.
  final List<String> requires;

  /// Input keys that must be filled in and valid to toggle a bool cell.
  final Set<String> flagRequiredFields;
}

const _bool = 'bool';
const _int = 'int';
const _int64 = 'int64';
const _num = 'number';
const _text = 'text';
const _int64MaxText = '9223372036854775807';
final _int64Max = BigInt.parse(_int64MaxText);
const instanceNetworkInterfacesSetting = 'pu_instance_network_interfaces';
const registrationFlag = 'pu_ff_registration_enable';

SettingField _flag(String key, String ru, String en) =>
    SettingField(key, kind: _bool, titles: {'ru': ru, 'en': en});

SettingField _whole(
  String key,
  num min,
  num max, {
  required String ru,
  required String en,
}) => SettingField(
  key,
  kind: _int,
  min: min,
  max: max,
  titles: {'ru': ru, 'en': en},
);

SettingField _real(
  String key,
  num min,
  num max, {
  required String ru,
  required String en,
  bool nullable = false,
}) => SettingField(
  key,
  kind: _num,
  min: min,
  max: max,
  nullable: nullable,
  titles: {'ru': ru, 'en': en},
);

SettingField _resourceLimit(String key, String ru, String en) =>
    SettingField(key, kind: _int64, titles: {'ru': ru, 'en': en});

SettingField _line(
  String key, {
  required String ru,
  required String en,
  String? hint,
}) => SettingField(key, kind: _text, titles: {'ru': ru, 'en': en}, hint: hint);

/// Leaf screens hold at most six fields, so those cells stay on the first ring
/// around Back. Instance is the menu that continues onto the second ring.
final settingCategories = <SettingCategory>[
  SettingCategory(
    id: 'instance',
    titles: {'ru': 'Инстанс', 'en': 'Instance'},
    icon: 'assets/icons/objects/instance.svg',
    links: [
      'instance-flags',
      'instance-basic',
      'users',
      'registry',
      'units',
      'github',
      'logs',
      'contacts',
      'rest',
    ],
  ),
  SettingCategory(
    id: 'instance-flags',
    titles: {'ru': 'Флаги', 'en': 'Flags'},
    icon: 'assets/icons/status/flag.svg',
    fields: [
      _flag(
        registrationFlag,
        'Регистрация новых аккаунтов',
        'New account registration',
      ),
      _flag('pu_ff_federation_enable', 'Федерация', 'Federation'),
      _real(
        'pu_instance_grpc_timeout',
        1,
        120,
        ru: 'Таймаут gRPC (с)',
        en: 'gRPC timeout (s)',
      ),
      _real(
        'pu_instance_unit_io_ttl',
        1,
        20,
        ru: 'Срок жизни сообщения UnitIO (с)',
        en: 'UnitIO message lifetime (s)',
      ),
      _real(
        'pu_instance_ntp_tolerance',
        0.001,
        5,
        ru: 'Допуск NTP (с)',
        en: 'NTP tolerance (s)',
      ),
      _real(
        'pu_instance_federation_publication_interval',
        10800,
        57600,
        ru: 'Интервал публикации (с)',
        en: 'Publication interval (s)',
      ),
    ],
  ),
  SettingCategory(
    id: 'contacts',
    titles: {'ru': 'Контакты', 'en': 'Contacts'},
    icon: 'assets/icons/services/phone.svg',
    fields: [
      _line(
        'pu_instance_owner_email',
        ru: 'Email владельца',
        en: 'Owner email',
        hint: 'mail@host',
      ),
      _line(
        'pu_instance_owner_tg',
        ru: 'Телеграм контакт',
        en: 'Owner Telegram',
        hint: '@username',
      ),
      _real(
        'pu_instance_lat',
        -90,
        90,
        ru: 'Широта',
        en: 'Latitude',
        nullable: true,
      ),
      _real(
        'pu_instance_lon',
        -180,
        180,
        ru: 'Долгота',
        en: 'Longitude',
        nullable: true,
      ),
    ],
  ),
  SettingCategory(
    id: 'resource-limits',
    titles: {'ru': 'Лимиты ресурсов', 'en': 'Resource limits'},
    icon: 'assets/icons/status/flag.svg',
    fields: [
      _resourceLimit(
        'pu_instance_pg_size_limit',
        'PostgreSQL (МиБ)',
        'PostgreSQL (MiB)',
      ),
      _resourceLimit(
        'pu_instance_cc_size_limit',
        'ClickHouse (МиБ)',
        'ClickHouse (MiB)',
      ),
      _resourceLimit(
        'pu_instance_network_speed_limit',
        'Лимит скорости (МиБ/с)',
        'Bandwidth limit (MiB/s)',
      ),
      _resourceLimit(
        'pu_instance_network_monthly_traffic_limit',
        'Месячный трафик (ГиБ)',
        'Monthly traffic (GiB)',
      ),
      _whole(
        'pu_instance_network_traffic_reset_day',
        1,
        31,
        ru: 'День сброса трафика',
        en: 'Traffic reset day',
      ),
      _line(
        instanceNetworkInterfacesSetting,
        ru: 'Сетевые интерфейсы',
        en: 'Network interfaces',
        hint: 'auto',
      ),
    ],
  ),
  SettingCategory(
    id: 'users',
    titles: {'ru': 'Пользователи', 'en': 'Users'},
    icon: 'assets/icons/sections/account.svg',
    fields: [
      _whole(
        'pu_instance_user_max_count',
        1,
        1000000,
        ru: 'Макс. юзеров',
        en: 'Max users',
      ),
      _whole(
        'pu_instance_user_auth_token_expiration',
        600,
        604800,
        ru: 'Срок токена (с)',
        en: 'Token TTL (s)',
      ),
    ],
  ),
  SettingCategory(
    id: 'instance-basic',
    titles: {'ru': 'Базовые', 'en': 'Basic'},
    icon: 'assets/icons/actions/settings.svg',
    fields: [
      _whole(
        'pu_instance_cipher_max_length',
        100000,
        5000000,
        ru: 'Лимит шифра (Б)',
        en: 'Cipher max (B)',
      ),
      _real(
        'pu_instance_http_connect_timeout',
        1,
        60,
        ru: 'Таймаут соед. (с)',
        en: 'Connect timeout',
      ),
      _real(
        'pu_instance_http_timeout',
        1,
        120,
        ru: 'HTTP таймаут (с)',
        en: 'HTTP timeout (s)',
      ),
      _whole(
        'pu_instance_max_pagination_size',
        1,
        500,
        ru: 'Пагинация',
        en: 'Pagination size',
      ),
      _whole(
        'pu_instance_max_state_size',
        4096,
        65536,
        ru: 'Макс. стейт (Б)',
        en: 'Max state (B)',
      ),
      _whole(
        'pu_instance_retention_days',
        1,
        120,
        ru: 'Хранение пиров (дн)',
        en: 'Retention (days)',
      ),
    ],
  ),
  SettingCategory(
    id: 'registry',
    titles: {'ru': 'Репозитории', 'en': 'Repositories'},
    icon: 'assets/icons/sections/git.svg',
    fields: [
      _whole(
        'pu_instance_repo_min_interval_sync',
        1,
        1800,
        ru: 'Интервал синка (с)',
        en: 'Sync interval (s)',
      ),
    ],
  ),
  SettingCategory(
    id: 'units',
    titles: {'ru': 'Аппараты', 'en': 'Units'},
    icon: 'assets/icons/sections/micro.svg',
    fields: [
      _whole(
        'pu_instance_unit_state_send_interval',
        1,
        600,
        ru: 'Отправка стейта (с)',
        en: 'State interval (s)',
      ),
    ],
  ),
  SettingCategory(
    id: 'rest',
    titles: {'ru': 'Лимиты REST', 'en': 'REST limits'},
    fields: [
      SettingField(
        'pu_http_limit_mode',
        kind: 'enum',
        titles: {'ru': 'Режим', 'en': 'Mode'},
        options: ['observe', 'enforce'],
      ),
      _whole(
        'pu_http_global_rps',
        1,
        100000,
        ru: 'Общий лимит (RPS)',
        en: 'Total RPS',
      ),
      _whole(
        'pu_http_anonymous_rps',
        1,
        100000,
        ru: 'На IP (RPS)',
        en: 'RPS per IP',
      ),
      _whole(
        'pu_http_agent_rps',
        1,
        100000,
        ru: 'На User или Unit (RPS)',
        en: 'RPS per User or Unit',
      ),
    ],
  ),
  SettingCategory(
    id: 'mqtt',
    titles: {'ru': 'MQTT', 'en': 'MQTT'},
    icon: 'assets/icons/services/wifi.svg',
    links: ['mqtt-basic', 'mqtt-clients'],
  ),
  SettingCategory(
    id: 'mqtt-basic',
    titles: {'ru': 'Базовые', 'en': 'Basic'},
    icon: 'assets/icons/actions/settings.svg',
    fields: [
      _whole(
        'pu_mqtt_keepalive',
        1,
        600,
        ru: 'Keepalive (с)',
        en: 'Keepalive (s)',
      ),
      _whole('pu_mqtt_max_qos', 0, 2, ru: 'Макс. QoS', en: 'Max QoS'),
      _whole(
        'pu_mqtt_max_len_message_queue',
        1,
        1024,
        ru: 'Очередь сообщ.',
        en: 'Queue length',
      ),
      _whole(
        'pu_mqtt_max_payload_size',
        1,
        4096,
        ru: 'Payload (КБ)',
        en: 'Payload size (KB)',
      ),
      _whole(
        'pu_mqtt_max_topic_alias',
        0,
        256,
        ru: 'Topic alias',
        en: 'Topic aliases',
      ),
      _whole(
        'pu_mqtt_max_topic_levels',
        5,
        32,
        ru: 'Уровни топика',
        en: 'Topic levels',
      ),
    ],
  ),
  SettingCategory(
    id: 'mqtt-clients',
    titles: {'ru': 'Клиенты', 'en': 'Clients'},
    icon: 'assets/icons/sections/instances.svg',
    fields: [
      _whole(
        'pu_mqtt_max_client_id_len',
        1,
        1024,
        ru: 'Длина Client ID',
        en: 'Client ID len',
      ),
      _whole(
        'pu_mqtt_max_clients',
        1,
        1024,
        ru: 'Макс. клиентов',
        en: 'Max clients',
      ),
      _line(
        'pu_mqtt_client_max_bytes_rate',
        ru: 'Лимит трафика',
        en: 'Bytes rate',
        hint: '1MB/s',
      ),
      _line(
        'pu_mqtt_client_max_messages_rate',
        ru: 'Лимит сообщ.',
        en: 'Messages rate',
        hint: '30/s',
      ),
      _line(
        'pu_mqtt_max_client_connection_rate',
        ru: 'Лимит подключ.',
        en: 'Connect rate',
        hint: '20/s',
      ),
    ],
  ),
  SettingCategory(
    id: 'datapipe',
    titles: {'ru': 'DataPipe', 'en': 'DataPipe'},
    icon: 'assets/icons/objects/pipe.svg',
    fields: [_flag('pu_ff_datapipe_enable', 'DataPipe Вкл ?', 'DataPipe on?')],
    links: ['datapipe-basic', 'datapipe-link'],
  ),
  SettingCategory(
    id: 'datapipe-basic',
    titles: {'ru': 'Базовые', 'en': 'Basic'},
    icon: 'assets/icons/actions/settings.svg',
    requires: ['pu_ff_datapipe_enable'],
    fields: [
      _whole(
        'pu_datapipe_buffer_flush_interval',
        1,
        3600,
        ru: 'Сброс буфера (с)',
        en: 'Buffer flush (s)',
      ),
      _whole(
        'pu_datapipe_buffer_max_size',
        1,
        1000000,
        ru: 'Буфер Pipe',
        en: 'Buffer max size',
      ),
      _whole(
        'pu_datapipe_config_sync_interval',
        1,
        86400,
        ru: 'Синк конфига (с)',
        en: 'Config sync (s)',
      ),
      _flag(
        'pu_datapipe_default_last_value_enable',
        'Последнее значение по умолчанию',
        'Default last value',
      ),
      _whole(
        'pu_datapipe_limit_unit_io_per_one_panel',
        1,
        32,
        ru: 'UnitIO на панель',
        en: 'UnitIO per panel',
      ),
      _whole(
        'pu_datapipe_nrecords_cleanup_interval',
        1,
        604800,
        ru: 'Очистка записей (с)',
        en: 'Cleanup (s)',
      ),
    ],
  ),
  SettingCategory(
    id: 'datapipe-link',
    titles: {'ru': 'Соединение', 'en': 'Connection'},
    icon: 'assets/icons/objects/chain.svg',
    requires: ['pu_ff_datapipe_enable'],
    fields: [
      _whole(
        'pu_datapipe_mqtt_keepalive',
        1,
        600,
        ru: 'Keepalive (с)',
        en: 'Keepalive (s)',
      ),
    ],
  ),
  SettingCategory(
    id: 'notifications',
    titles: {'ru': 'Уведомления', 'en': 'Notifications'},
    icon: 'assets/icons/sections/notifications.svg',
    links: ['notifications-basic', 'notifications-telegram'],
  ),
  SettingCategory(
    id: 'notifications-basic',
    titles: {'ru': 'Базовые', 'en': 'Basic'},
    icon: 'assets/icons/actions/settings.svg',
    fields: [
      _whole(
        'pu_notification_data_pipe_alert_batch',
        1,
        1000,
        ru: 'Пачка алертов',
        en: 'Alert batch',
      ),
      _whole(
        'pu_notification_small_text_limit',
        1,
        96,
        ru: 'Короткий текст',
        en: 'Short text len',
      ),
      _whole(
        'pu_notification_stream_maxlen',
        1,
        10000,
        ru: 'Буфер стрима',
        en: 'Stream maxlen',
      ),
    ],
  ),
  SettingCategory(
    id: 'notifications-telegram',
    titles: {'ru': 'Телеграм бот', 'en': 'Telegram Bot'},
    icon: 'assets/icons/services/telegram.svg',
    requires: ['pu_ff_telegram_bot_enable'],
    fields: [
      _whole(
        'pu_notification_telegram_alert_text_limit',
        1,
        4096,
        ru: 'Лимит текста TG',
        en: 'TG alert len',
      ),
      _whole(
        'pu_notification_telegram_instance_rate',
        1,
        30,
        ru: 'Частота TG инст.',
        en: 'TG instance rate',
      ),
      _real(
        'pu_notification_telegram_user_interval_seconds',
        1,
        60,
        ru: 'Интервал TG (с)',
        en: 'TG user interval',
      ),
    ],
  ),
  SettingCategory(
    id: 'telegram',
    titles: {'ru': 'Телеграм бот', 'en': 'Telegram Bot'},
    icon: 'assets/icons/services/telegram.svg',
    links: ['telegram-link', 'telegram-look'],
  ),
  SettingCategory(
    id: 'telegram-link',
    titles: {'ru': 'Подключение', 'en': 'Connection'},
    icon: 'assets/icons/objects/key.svg',
    flagRequiredFields: {
      'pu_telegram_token',
      'pu_telegram_bot_mode',
      'pu_telegram_bot_link',
    },
    fields: [
      _flag('pu_ff_telegram_bot_enable', 'Бот Вкл ?', 'Bot on?'),
      _line(
        'pu_telegram_token',
        ru: 'Токен бота',
        en: 'Bot token',
        hint: '123456:ABC-def',
      ),
      const SettingField(
        'pu_telegram_bot_mode',
        kind: 'enum',
        titles: {'ru': 'Режим бота', 'en': 'Bot mode'},
        options: ['webhook', 'pooling'],
      ),
      _line(
        'pu_telegram_bot_link',
        ru: 'Ссылка на бота',
        en: 'Bot link',
        hint: 'https://t.me/bot',
      ),
      _whole(
        'pu_telegram_git_hash_length',
        1,
        16,
        ru: 'Длина git-хеша',
        en: 'Git hash len',
      ),
      _line(
        'pu_telegram_proxy_url',
        ru: 'Прокси URL',
        en: 'Proxy URL',
        hint: 'socks5://...',
      ),
    ],
  ),
  SettingCategory(
    id: 'telegram-look',
    titles: {'ru': 'Визуальные', 'en': 'Visual'},
    icon: 'assets/icons/sections/library.svg',
    requires: ['pu_ff_telegram_bot_enable'],
    fields: [
      _whole(
        'pu_telegram_header_entity_length',
        1,
        64,
        ru: 'Длина заголовка',
        en: 'Header length',
      ),
      _whole(
        'pu_telegram_items_per_page',
        1,
        20,
        ru: 'Записей на стр.',
        en: 'Items per page',
      ),
    ],
  ),
  SettingCategory(
    id: 'logs',
    titles: {'ru': 'Логи', 'en': 'Logs'},
    icon: 'assets/icons/sections/library.svg',
    fields: [
      const SettingField(
        'pu_instance_log_format',
        kind: 'enum',
        titles: {'ru': 'Формат лога', 'en': 'Log format'},
        options: ['json', 'plain'],
      ),
      const SettingField(
        'pu_instance_log_min_level',
        kind: 'enum',
        titles: {'ru': 'Уровень лога', 'en': 'Log level'},
        options: ['DEBUG', 'INFO', 'WARNING', 'ERROR', 'CRITICAL'],
      ),
    ],
  ),
  SettingCategory(
    id: 'github',
    titles: {'ru': 'GitHub', 'en': 'GitHub'},
    icon: 'assets/icons/objects/key.svg',
    fields: [
      _line(
        'pu_instance_github_token_name',
        ru: 'Имя токена',
        en: 'Token name',
        hint: 'username',
      ),
      _line(
        'pu_instance_github_token_pat',
        ru: 'Токен PAT',
        en: 'Token PAT',
        hint: 'ghp_...',
      ),
    ],
  ),
];

SettingCategory? settingCategory(String id) {
  for (final category in settingCategories) {
    if (category.id == id) return category;
  }
  return null;
}

/// True when every flag in [category.requires] is on.
bool settingSectionOpen(SettingCategory category, Map<String, Object?> values) {
  for (final key in category.requires) {
    if (values[key] != true) return false;
  }
  return true;
}

/// True when a bool cell on [category] may be toggled.
///
/// Each field required by the flag must already hold a valid value.
bool settingFieldsReady(SettingCategory category, Map<String, Object?> values) {
  for (final field in category.fields) {
    if (!category.flagRequiredFields.contains(field.key)) continue;
    final text = '${values[field.key] ?? ''}'.trim();
    if (text.isEmpty || parseSetting(field, text) == null) return false;
  }
  return true;
}

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _telegramTokenRe = RegExp(r'^\d+:[A-Za-z0-9_-]+$');
final _countRateRe = RegExp(r'^[1-9]\d*(/[smh])?$');
final _bytesRateRe = RegExp(
  r'^[1-9]\d*(?:\.\d+)?(?:KB|MB|GB|B)/[smh]$',
  caseSensitive: false,
);

/// Why [raw] cannot be saved, or null when it can.
///
/// Shown under the field. A range on the cell edge is the hint; this is the check.
String? settingIssue(SettingField field, String raw, String language) {
  final text = raw.trim();
  if (field.nullable && text.isEmpty) return null;
  if (parseSetting(field, raw) != null) return null;
  if (text.isEmpty) {
    return localized(language, 'Пустое значение', 'Empty value');
  }
  if (field.kind == 'int' || field.kind == 'number') {
    final number = field.kind == 'int'
        ? int.tryParse(text)
        : num.tryParse(text);
    if (number == null) {
      return localized(language, 'Нужно число', 'Need a number');
    }
    final range = field.rangeHint();
    if (range != null) {
      return localized(language, 'Вне диапазона $range', 'Outside $range');
    }
  }
  final hint = field.rangeHint();
  if (hint != null) {
    return localized(language, 'Не подходит: $hint', 'Does not match: $hint');
  }
  return localized(language, 'Некорректное значение', 'Invalid value');
}

/// A value the settings patch will accept, or null when [raw] is not valid.
Object? parseSetting(SettingField field, String raw) {
  final text = raw.trim();
  if (field.nullable && text.isEmpty) return null;
  switch (field.kind) {
    case 'bool':
      if (text == 'true') return true;
      if (text == 'false') return false;
      return null;
    case 'int':
      final value = int.tryParse(text);
      if (value == null) return null;
      if (field.min != null && value < field.min!) return null;
      if (field.max != null && value > field.max!) return null;
      return value;
    case _int64:
      final value = BigInt.tryParse(text, radix: 10);
      if (value == null || value < BigInt.one || value > _int64Max) return null;
      return value;
    case 'number':
      final value = num.tryParse(text);
      if (value == null) return null;
      if (field.min != null && value < field.min!) return null;
      if (field.max != null && value > field.max!) return null;
      return value;
    case 'enum':
      return field.options.contains(text) ? text : null;
    default:
      if (text.isNotEmpty) {
        if (field.key == 'pu_instance_owner_email' &&
            !_emailRe.hasMatch(text)) {
          return null;
        }
        if (field.key == 'pu_telegram_token' &&
            !_telegramTokenRe.hasMatch(text)) {
          return null;
        }
        if ((field.key == 'pu_mqtt_max_client_connection_rate' ||
                field.key == 'pu_mqtt_client_max_messages_rate') &&
            !_countRateRe.hasMatch(text)) {
          return null;
        }
        if (field.key == 'pu_mqtt_client_max_bytes_rate' &&
            !_bytesRateRe.hasMatch(text)) {
          return null;
        }
      } else if (field.key == 'pu_mqtt_max_client_connection_rate' ||
          field.key == 'pu_mqtt_client_max_messages_rate' ||
          field.key == 'pu_mqtt_client_max_bytes_rate') {
        return null;
      }
      return text;
  }
}
