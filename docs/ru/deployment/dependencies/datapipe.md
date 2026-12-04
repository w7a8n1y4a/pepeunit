# DataPipe

DataPipe работает в Rust-процессе `backend`. Он принимает MQTT-сообщения через внутреннее подключение к [EMQX](/deployment/dependencies/emqx), проверяет типы и права IO, передаёт значения по связям и собирает телеметрию. Сбор данных на отдельном IO настраивается в [редакторе DataPipe](/user/datapipe/datapipe).

## Как работает

1. Сервер читает конфигурацию IO и связи из PostgreSQL и обновляет её после изменений.
2. MQTT-сообщения проходят проверку по контракту из `unit.yml`. Включённый конвейер применяет фильтры, преобразования, политику хранения и условия уведомлений.
3. `LastValue` хранится в PostgreSQL. Исторические политики и логи Unit записываются пакетами в ClickHouse. В ClickHouse также хранится статистика запросов и байтов IO.

## Настройка

Используются `PU_MQTT_INTERNAL_HOST` и `PU_MQTT_INTERNAL_PORT` из [окружения Backend](/deployment/env-variables/backend). `Owner` меняет [интервалы и лимиты](/deployment/instance-settings#datapipe) в клиенте. `pu_ff_datapipe_enable` управляет сбором данных и доступностью настроек, `pu_ff_notification_enable` управляет уведомлениями.

## Логи

Логи конвейера идут в общий журнал сервера. Для просмотра используйте `docker compose logs -f backend`.
