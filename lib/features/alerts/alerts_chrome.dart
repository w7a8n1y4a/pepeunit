import 'package:flutter/material.dart';

import '../../alerts/notice.dart';
import '../../instances/instance.dart';
import '../../locale/languages.dart';
import '../../navigation/sections.dart';

Color get alertsColor => sectionById('alerts')!.color;

String noticeReadLabel(String language, String read) {
  switch (read) {
    case 'all':
      return localized(language, 'Все', 'All');
    case 'read':
      return localized(language, 'Прочитанные', 'Read');
    default:
      return localized(language, 'К прочтению', 'To read');
  }
}

String noticeStatusLabel(String language, {required bool read}) {
  if (read) return localized(language, 'Прочитана', 'Read');
  return localized(language, 'Не прочитана', 'Unread');
}

String noticeTypeLabel(String language, String type) => switch (type) {
  'InstanceDailyState' => localized(
    language,
    'Суточная сводка инстанса',
    'Daily instance summary',
  ),
  'InstanceResourceLimit' => localized(
    language,
    'Лимит ресурсов',
    'Resource limit',
  ),
  'UnitDailySummary' => localized(
    language,
    'Суточная сводка аппаратов',
    'Daily device summary',
  ),
  'DataPipeAlert' => localized(
    language,
    'Оповещение DataPipe',
    'DataPipe alert',
  ),
  'FederationKeyMismatch' => localized(
    language,
    'Ключ инстанса изменился',
    'Instance key changed',
  ),
  'FederationPending' => localized(
    language,
    'Обнаружен новый инстанс',
    'New instance detected',
  ),
  'FederationLink' => localized(language, 'Связь UnitIO', 'UnitIO link'),
  'FirmwareUpdateFailed' => localized(
    language,
    'Ошибка обновления прошивки',
    'Firmware update failed',
  ),
  'ExportAccount' => localized(language, 'Экспорт аккаунта', 'Account export'),
  'ImportAccount' => localized(language, 'Импорт аккаунта', 'Account import'),
  'Calibration' => localized(language, 'Калибровка', 'Calibration'),
  'OwnerAnnouncement' => localized(
    language,
    'Сообщение владельца',
    'Owner announcement',
  ),
  'IntegrationTests' => localized(
    language,
    'Интеграционные тесты',
    'Integration tests',
  ),
  'ScanAllPeers' => localized(language, 'Сканирование сети', 'Network scan'),
  'ScanPeer' => localized(language, 'Сканирование инстанса', 'Instance scan'),
  'UpdateAllRepos' => localized(
    language,
    'Обновление репозиториев',
    'Repository updates',
  ),
  'UpdateRepo' => localized(
    language,
    'Обновление репозитория',
    'Repository update',
  ),
  'UpdateAllUnitsFirmware' => localized(
    language,
    'Обновление всех прошивок',
    'All unit firmware updates',
  ),
  'RebootInstance' => localized(
    language,
    'Перезагрузка инстанса',
    'Instance restart',
  ),
  _ => type,
};

String noticeSummary(String language, Notice notice) =>
    switch ((notice.type, notice.smallText)) {
      ('FederationKeyMismatch', _) => _keyMismatchSummary(notice),
      ('FederationLink', 'Pending') when notice.linkStatus == null => localized(
        language,
        'Ожидает подписи',
        'Awaiting signature',
      ),
      ('FederationLink', 'Active') when notice.linkStatus == null => localized(
        language,
        'Активна',
        'Active',
      ),
      _ => notice.smallText,
    };

String _keyMismatchSummary(Notice notice) {
  final text = notice.smallText;
  final url = notice.peer?.url ?? '';
  if (url.isEmpty) return text;
  final host = instanceSite(url)?.authority ?? url;
  if (text == host || text.startsWith('$host ·')) return text;
  return text.isEmpty ? url : '$url · $text';
}

String noticeIcon(String type) {
  switch (type) {
    case 'InstanceDailyState':
      return 'assets/icons/status/exclaim.svg';
    case 'FederationKeyMismatch':
    case 'InstanceResourceLimit':
      return 'assets/icons/status/error.svg';
    case 'UnitDailySummary':
      return 'assets/icons/sections/micro.svg';
    case 'DataPipeAlert':
      return 'assets/icons/objects/pipe.svg';
    case 'FederationLink':
      return 'assets/icons/objects/links.svg';
    case 'FirmwareUpdateFailed':
      return 'assets/icons/status/error.svg';
    case 'ExportAccount':
    case 'ImportAccount':
      return 'assets/icons/sections/account.svg';
    case 'IntegrationTests':
      return 'assets/icons/objects/rorschach.svg';
    case 'ScanAllPeers':
      return 'assets/icons/sections/instances.svg';
    case 'FederationPending':
    case 'ScanPeer':
      return 'assets/icons/objects/instance.svg';
    case 'UpdateAllRepos':
      return 'assets/icons/actions/reload.svg';
    case 'UpdateRepo':
      return 'assets/icons/objects/repo.svg';
    case 'UpdateAllUnitsFirmware':
      return 'assets/icons/actions/send.svg';
    case 'RebootInstance':
      return 'assets/icons/actions/power.svg';
    default:
      return 'assets/icons/sections/notifications.svg';
  }
}
