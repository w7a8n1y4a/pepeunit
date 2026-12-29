# Развёртывание Pepeunit через Docker

Инструкция для первого запуска `pepeunit_deploy`. Compose возьмёт образы из `docker-compose.yml` и создаст новые тома PostgreSQL и ClickHouse.

- Для нового инстанса [установите Docker и Compose](/deployment/docker/install-docker).
- Если на хосте уже есть данные, сначала прочитайте [порядок обновления](/deployment/docker/backup-update#обновление).
- Для Backend из исходников используйте [запуск из консоли](/deployment/dependencies/backend#запуск-из-консоли).

Выберите доступный аппаратам адрес и решите, где завершается HTTPS, до регистрации устройств.

```bash
git clone https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy.git
cd pepeunit_deploy
```

## Файл настроек

Выполните одну команду для выбранного варианта. Если файл настроек уже существует, редактируйте его, чтобы сохранить ключи.

| Установка | Команда для первого запуска |
| --- | --- |
| Локальная | `cp .env.local.example .env.local` |
| Публичная | `cp .env.global.example .env.global` |

При наличии обоих файлов генератор выберет `.env.local`.

### Локальный инстанс

Откройте скопированный файл в редакторе. Для машины с адресом `192.168.0.22` в локальной сети проверьте следующие строки. Сохраните остальные строки образца и смените оба пароля баз.

```dotenv
PU_DOMAIN=192.168.0.22
PU_SECURE=False
PU_MQTT_HOST=192.168.0.22
PU_MQTT_PORT=1883
PU_FEDERATION_MODE=Auto
```

### Публичный инстанс

1. Для публичного адреса задайте `PU_DOMAIN=unit.example.com` и `PU_SECURE=True`.
2. В `PU_MQTT_HOST` укажите имя брокера, которое разрешается на устройствах.
3. Если инстанс работает за NAT без входящего gRPC, выберите `PU_FEDERATION_MODE=Local` даже при HTTPS.

### Обязательные параметры

| Переменная | Значение |
| --- | --- |
| `PU_DOMAIN`, `PU_SECURE` | Доступный клиенту и контейнерам домен или IP без схемы. `False` для HTTP в локальной сети, `True` для HTTPS |
| `PU_MQTT_HOST`, `PU_MQTT_PORT` | Адрес и порт брокера для устройств. Для локальной установки используйте IP сервера и порт 1883 |
| `PU_POSTGRES_DATABASE_URL` | Укажите `postgresql://user:password@postgres:5432/pepeunit` со своими реквизитами |
| `PU_CLICKHOUSE_DATABASE_URL` | Нативный DSN, например `clickhouse://admin:password@clickhouse:9000/default`. Задайте свой пароль |
| `PU_MQTT_USERNAME`, `PU_MQTT_PASSWORD` | Реквизиты администратора EMQX. Для нового брокера можно оставить `<32-bit-key>` в поле пароля для генерации |
| `PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | При первой установке оставьте `<32-bit-key>`. Генератор создаст ключи и сохранит их в этом файле |

Базовый путь REST — `/api/v1`. Swagger открывается по `/docs`. В [справочнике переменных](/deployment/env-variables/backend) описаны режимы федерации и подключение к внутренним сервисам.

## Генерация конфигов

Запустите `bash make_env.sh` на хосте перед первым стартом и после изменения настроек. Скрипт создаёт `.env` для Compose и конфигурации Nginx и Prometheus из шаблонов.

Для проверки без записи файлов используйте `bash make_env.sh --dry-run`.

| Файл | Как использовать |
| --- | --- |
| `.env.local` или `.env.global` | Редактируйте здесь. Генератор допишет созданные ключи |
| `.env` | Окружение для Compose. Следующий запуск генератора перезапишет файл |
| `data/nginx/nginx.conf`, `data/prometheus/prometheus.yml` | Конфигурации из одноимённых файлов с суффиксом `.template`. Постоянные изменения вносите в шаблоны |
| `identity.pem` | Приватный ключ инстанса. Храните резервную копию вместе с настройками и ограничьте доступ |

Режим `--dry-run` проверяет значения и шаблоны. Создание ключа, права на файл и доступность образов проверяются на следующих шагах.

### Приватный ключ инстанса

Скрипт создаёт приватный ключ инстанса `./identity.pem` рядом с `.env` или проверяет существующий. Если OpenSSL на хосте поддерживает ML-DSA-87, скрипт использует его. Иначе он однократно запускает `pepeunit federation-key` из образа Backend.

Для ключа федерации скрипт записывает в `.env` только путь `PU_FEDERATION_KEY_FILE=/app/identity.pem`. Compose подключает файл только к Backend в режиме чтения.

:::warning
`serve` не создаёт ключ. При утрате файла восстановите исходный ключ из [бэкапа](/deployment/docker/backup-update).
:::

## Порты

| Адрес на хосте | Назначение |
| --- | --- |
| `80` | HTTP для клиента, REST и gRPC через Nginx |
| `1883` | Подключение аппаратов по MQTT без шифрования |
| `127.0.0.1:18083` | Локальный доступ к API управления EMQX |

Backend, базы и сервисы мониторинга доступны по сети Compose. Для публичного запуска настройте [TLS-прокси](/deployment/nginx#nginx-reverse-proxy).

Для API управления EMQX штатный Backend использует внутренний адрес `http://emqx:18083`. Оставьте внешний порт управления на loopback.

## Ресурсы контейнеров

- [Настройки инстанса](/deployment/instance-settings#rest) задают режим и частоту REST-запросов.
- В Compose уже заданы пределы процессов и ротация журналов, лимиты соединений PostgreSQL и Redis, память Redis и хранение метрик Prometheus.
- В конфиге ClickHouse ограничены время запроса, память, объём чтения и результата.

Для жёсткого предела диска выделите отдельные тома или задайте квоты на хосте. Оставьте свободное место для WAL PostgreSQL, слияний ClickHouse и временных файлов экспорта.

## Запуск

Выполните команды на хосте из `pepeunit_deploy`. При ошибке остановитесь на этом шаге.

### 1. Проверьте конфигурацию

```bash
bash make_env.sh --dry-run
bash make_env.sh
docker compose config --quiet
```

### 2. Загрузите образы и запустите стек

```bash
docker compose pull
docker compose up -d
docker compose ps -a
docker compose logs --tail=100 backend
```

### 3. Проверьте сервер и прокси

Дождитесь статуса `healthy` у PostgreSQL и ClickHouse. Backend при старте применит миграции и настроит EMQX. Проверьте версию, прокси и доступность API, подставив свой адрес в `ORIGIN`.

```bash
docker compose exec -T backend /app/bin/pepeunit --version
docker compose exec -T nginx nginx -t
ORIGIN=http://192.168.0.22
curl -fsS "$ORIGIN/api/v1/openapi.json" -o /dev/null
curl -sS -o /dev/null -w '%{http_code}\n' "$ORIGIN/api/v1/instance"
```

- Ожидайте `pepeunit 1.7.0` для штатного образа, успешную проверку Nginx и доступную схему.
- Последний запрос без токена должен вернуть `403`.
- В браузере откройте `/` и `/docs`. Путь `GET /api/v1` возвращает `404`.

### Если запуск не удался

| Симптом | Что проверить |
| --- | --- |
| `Missing identity.pem` или `Permission denied` | Файл на хосте, пакет `acl`, доступ UID `10001`. После восстановления ключа повторите `bash make_env.sh` |
| Контейнер Backend перезапускается | Посмотрите `docker compose logs --tail=100 backend postgres clickhouse emqx`. Сверьте адреса и реквизиты сервисов с настройками |
| `502` через Nginx | Сначала дождитесь запуска Backend. Проверьте `docker compose ps -a` и [маршруты прокси](/deployment/nginx) |
| Веб-клиент открылся, но вход не работает | Проверьте `/instance-config.json` и сравните адрес с `ORIGIN`. Проверьте HTTPS и доступность API с устройства |

## Регистрация и Owner

### Создайте аккаунт

1. Откройте веб-клиент по адресу `PU_DOMAIN`, [создайте ключ и войдите на свой инстанс](/user/start).
2. Сохраните приватный ключ. При первом входе инстанс зарегистрирует аккаунт с ролью `User`.
3. Задайте и сохраните логин в [профиле](/user/account#профиль).

### Найдите UUID пользователя

Следующие команды выполняет оператор с доступом к Docker на хосте инстанса. Из `pepeunit_deploy` найдите UUID нужного аккаунта по логину. У аккаунта должен быть статус `Active`.

Логины могут совпадать. Скопируйте отпечаток ключа в профиле и сверьте его с `hash_public_key` перед назначением владельца.

```bash
docker compose exec -T postgres sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT uuid, login, role, status, hash_public_key FROM users ORDER BY create_datetime DESC;"'
```

### Назначьте владельца

Подставьте UUID вместо `USER_UUID`. Compose запустит подкоманду `set-owner` серверного бинарника внутри работающего контейнера `backend`.

```bash
docker compose exec -T backend /app/bin/pepeunit set-owner USER_UUID
```

При успехе команда выведет `Owner set:` с логином и UUID. Если у инстанса уже был владелец, он получит роль `User`.

Перезагрузите веб-страницу или заново откройте приложение, чтобы клиент перечитал роль, затем откройте [настройки инстанса](/deployment/instance-settings).

При развёртывании через Compose назначение `Owner` доступно оператору с правом запуска команд в контейнере. Для [запуска из исходников](/deployment/dependencies/backend#запуск-из-консоли) используйте `./bin/pepeunit set-owner USER_UUID` из `pepeunit_server` с окружением этого инстанса.

Убедитесь, что после входа открываются карточка инстанса и настройки владельца. Создайте первую [резервную копию](/deployment/docker/backup-update) и перенесите её на отдельный носитель.
