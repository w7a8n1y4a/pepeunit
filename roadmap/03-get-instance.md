# GetInstance

**Один запрос и один ответ обновляют обе карточки.** Инициатор отправляет свою карточку в `request`, адресат возвращает свою в `response` с тем же `request_id`. Встречный запрос и отдельная квитанция не нужны.

Раз в час инстанс обменивается карточками со всеми доступными пирами с взаимным `Trust`. [Плановый обмен](rules.md#один-обмен-на-пару-в-час) начинает сторона с меньшим `instance_key_hash`. [Вручную](rules.md#ручная-синхронизация) его может начать любая сторона.

При [прямом обмене](examples/03-get-instance.json) поля `route` и `signature` отсутствуют. В примере ниже `Global` и `Local` обмениваются подписанными карточками [через шлюз](rules.md#маршрут-getinstance). Шлюз пересылает сообщения без изменений.

## 1. Global → шлюз → Local · Запрос

`Global` создаёт `request_id`, указывает время отправки и подписывает запрос со своей карточкой.

```json
{
  "command": "GetInstance",
  "request_id": "f12e5c92-b375-4164-9162-3dea09069fe7",
  "route": [
    "0828f43a842322948e1ea881bbccc31cc9dd734ef849b3a19acb17e33fc2b04d",
    "6a2b1b827e3057c0f40e594c5e9ea2137c2672ae139e82df960a4ad43ba7b3cd",
    "8730671dc782fd2aa20e17821fff9512232e6e4df95657dd393ac66e5ed3f435"
  ],
  "request": {
    "instance": {
      "url": "https://global.example",
      "version": "1.7.0",
      "license": "AGPL-3.0-only",
      "swagger": "https://global.example/docs",
      "telegram_bot": "https://t.me/pepeunit_example_bot",
      "contacts": {
        "email": "owner@global.example",
        "telegram": "@pepeunit_example_owner"
      },
      "latitude": null,
      "longitude": null,
      "supported_protocol_versions": [
        "V1",
        "V1.1"
      ],
      "deprecated_protocol_versions": [],
      "feature_flags": {
        "pu_ff_datapipe_enable": true,
        "pu_ff_federation_enable": true,
        "pu_ff_notification_enable": true,
        "pu_ff_telegram_bot_enable": true
      },
      "settings": {
        "pu_instance_grpc_timeout": 10.0,
        "pu_instance_unit_io_ttl": 20.0,
        "pu_instance_ntp_tolerance": 1.0,
        "pu_instance_federation_publication_interval": 28800
      }
    },
    "time": {
      "instance_datetime": "2026-12-25T09:00:00.000Z",
      "last_successful_start_datetime": "2026-12-25T08:30:00.000Z"
    },
    "state": {
      "user_count": 12,
      "repo_count": 6,
      "unit_count": 24,
      "unit_io_count": 72,
      "internal_link_count": 8,
      "external_link_count": 3,
      "trust_peer_count": 3
    },
    "image_bin": "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAIAAADdvvtQAAABY0lEQVR42u3SQQ0AAAgDsSmZf1GIwQLh3aQKLpdp4S0SYCAMhIEwEBgIA2EgDAQGwkAYCAOBgTAQBsJAYCAMhIEwEAYCA2EgDISBwEAYCANhIDAQBsJAGAgMhIEwEAbCQGAgDISBMBAYCANhIAwEBsJAGAgDgYEwEAbCQGAgDISBMBAGAgNhIAyEgcBAGAgDYSAwEAbCQBgIDISBMBAGwkBgIAyEgTAQGAgDYSAMBAbCQBgIA4GBMBAGwkAYCAyEgTAQBgIDYSAMhIHAQBgIA2EgMBAGwkAYCAyEgTAQBsJAYCAMhIEwEBgIA2EgDAQGwkAYCAOBgTAQBsJAGAgMhIEwEAYCA2EgDISBwEAYCANhIDAQBsJAGAgDqYCBMBAGwkBgIAyEgTAQGAgDYSAMBAbCQBgIA4GBMBAGwkAYCAyEgTAQBgIDYSAMhIHAQBgIA2EgMBAGwkAYCAOBgTAQBsJAcLXeB4k0UJLaLAAAAABJRU5ErkJggg=="
  },
  "signature": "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"
}
```

`Local` проверяет маршрут, подпись, доверие и свежесть карточки. Сохраняет карточку `Global` и обновляет `last_success_datetime` для этого пира.

## 2. Local → шлюз → Global · Ответ

`Local` подписывает ответ со своей карточкой и отправляет его по обратному маршруту. У него нет публичного URL и настройки интервала публикаций между двумя `Global`.

```json
{
  "command": "GetInstance",
  "request_id": "f12e5c92-b375-4164-9162-3dea09069fe7",
  "route": [
    "8730671dc782fd2aa20e17821fff9512232e6e4df95657dd393ac66e5ed3f435",
    "6a2b1b827e3057c0f40e594c5e9ea2137c2672ae139e82df960a4ad43ba7b3cd",
    "0828f43a842322948e1ea881bbccc31cc9dd734ef849b3a19acb17e33fc2b04d"
  ],
  "response": {
    "instance": {
      "version": "1.7.0",
      "license": "AGPL-3.0-only",
      "contacts": {
        "email": "owner@local.example"
      },
      "latitude": null,
      "longitude": null,
      "supported_protocol_versions": [
        "V1"
      ],
      "deprecated_protocol_versions": [],
      "feature_flags": {
        "pu_ff_datapipe_enable": true,
        "pu_ff_federation_enable": true,
        "pu_ff_notification_enable": true,
        "pu_ff_telegram_bot_enable": false
      },
      "settings": {
        "pu_instance_grpc_timeout": 10.0,
        "pu_instance_unit_io_ttl": 20.0,
        "pu_instance_ntp_tolerance": 1.0
      }
    },
    "time": {
      "instance_datetime": "2026-12-25T09:00:00.045Z",
      "last_successful_start_datetime": "2026-12-24T11:15:00.000Z"
    },
    "state": {
      "user_count": 2,
      "repo_count": 1,
      "unit_count": 4,
      "unit_io_count": 12,
      "internal_link_count": 2,
      "external_link_count": 1,
      "trust_peer_count": 3
    },
    "image_bin": "iVBORw0KGgoAAAANSUhEUgAAAMAAAADACAIAAADdvvtQAAABY0lEQVR42u3SMQ0AAAgEsd/wLwllYIEwN6mCy2W64C0SYCAMhIEwEBgIA2EgDAQGwkAYCAOBgTAQBsJAYCAMhIEwEAYCA2EgDISBwEAYCANhIDAQBsJAGAgMhIEwEAbCQGAgDISBMBAYCANhIAwEBsJAGAgDgYEwEAbCQGAgDISBMBAGAgNhIAyEgcBAGAgDYSAwEAbCQBgIDISBMBAGwkBgIAyEgTAQGAgDYSAMBAbCQBgIA4GBMBAGwkAYCAyEgTAQBgIDYSAMhIHAQBgIA2EgMBAGwkAYCAyEgTAQBsJAYCAMhIEwEBgIA2EgDAQGwkAYCAOBgTAQBsJAGAgMhIEwEAYCA2EgDISBwEAYCANhIDAQBsJAGAgDqYCBMBAGwkBgIAyEgTAQGAgDYSAMBAbCQBgIA4GBMBAGwkAYCAyEgTAQBgIDYSAMhIHAQBgIA2EgMBAGwkAYCAOBgTAQBsJAcLXMTP7yg/r9ygAAAABJRU5ErkJggg=="
  },
  "signature": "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"
}
```

`Global` сверяет команду, ID, обратный маршрут, подпись и свежесть карточки. Сохраняет карточку `Local`, обновляет время успеха и измеряет задержку по своим монотонным часам.

## Если обмен прервался

| Ситуация | Результат |
| --- | --- |
| Шлюз не может доставить запрос | Шлюз возвращает подписанный `error` с исходным ID. |
| Адресат отклоняет запрос из-за лимита | Адресат подписывает `error` вместо `response`. Обе карточки остаются прежними. |
| Ответ потерялся | У адресата остаётся новая карточка инициатора. Инициатор сохраняет прежнюю карточку адресата и фиксирует `Timeout` по истечении [`grpc_timeout`](rules.md#grpc_timeout). |
| Дубль или устаревшая карточка | Данные и [срок хранения](rules.md#удаление-пира) остаются прежними. |

## Enum

| Статус | Условие |
| --- | --- |
| `null` | Результата ещё нет. |
| `Success` | Получена и сохранена свежая карточка конечного пира в запросе или ответе. |
| `Timeout` | Истёк срок запуска потока или ожидания ответа. |
| `Error` | Нет пути, получен отказ, поток оборвался или проверка завершилась ошибкой. |

| Код | Причина |
| --- | --- |
| `FederationDisabled` | Федерация выключена. Обмен недоступен. |
| `PeerTrustRequired` | Нет взаимного `Trust`. При отказе в доступе на старте потока — `PERMISSION_DENIED`. |
| `RouteUnavailable`, `StreamClosed` | Нет разрешённого маршрута или оборвался поток. |
| `PeerRateLimitExceeded` | Исчерпан лимит запроса или транзита. При устойчивом превышении ответственного соседа переводят в `Pending` и закрывают поток. |
| `InvalidSignature`, `InvalidFrame` | Не прошла проверка подписи, адресата или маршрута. Кадр отбрасывают. |
| `InvalidRequest`, `InvalidResponse` | Некорректная карточка в запросе или ответе. |
| `InvalidProtocolVersions` | Список поддерживаемых версий пуст или в нём отсутствует одна из устаревающих версий. |
| `RequestTimeout` | Инициатор не дождался ответа. Автоматического повтора нет. |
| `PeerRetentionExpired` | Истёк `peer_retention`. Применить [правила удаления](rules.md#удаление-пира). |
