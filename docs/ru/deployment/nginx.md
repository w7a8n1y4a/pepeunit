# Конфигурации Nginx

Веб-клиент и API используют один адрес инстанса. HTTP-интерфейсы и MQTT обслуживаются разными портами.

## Nginx Docker Compose

`make_env.sh` генерирует `data/nginx/nginx.conf` из шаблона. [Шаблон Nginx](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/data/nginx/nginx.conf.template)

| Путь | Куда поступает запрос |
| --- | --- |
| `/` | `frontend:80` |
| REST API `/api/v1/` и Swagger UI `/docs` | `pepeunit-http:5000` в отдельной сети Compose |
| `/api/v1/metrics` | Prometheus запрашивает метрики напрямую внутри сети Compose |

### Лимиты и адрес клиента

- Штатный Nginx пропускает до 30 запросов в секунду с одного IP и до 2000 запросов в секунду суммарно по основным маршрутам API.
- Для REST предел тела запроса составляет 50 МиБ.
- Шаблон ограничивает число одновременных соединений с одного IP до 20.

Nginx передаёт `X-Real-IP` по отдельной сети Compose со своего адреса `172.29.65.2`. При [запуске Backend из консоли](/deployment/dependencies/backend#запуск-из-консоли) передайте во флаге `--trusted-proxy` адрес, с которого подключается ваш прокси.

:::tip
При `429` сравните журналы Nginx и Backend. Сообщение `limiting requests` или `limiting connections` указывает на срабатывание ограничений Nginx. [Лимиты REST](/deployment/instance-settings#rest) в Backend действуют отдельно. При втором прокси проверьте, что в журнале Nginx видны адреса клиентов.
:::

### Запросы из браузера

- Браузер передаёт JWT пользователя в `x-auth-token`. Для запросов с другого источника Nginx обрабатывает `OPTIONS` и возвращает `204` с заголовками CORS.
- Для `/api/v1/notifications/stream` оставьте буферизацию выключенной.
- Пути `/redoc` и `/docs/oauth2-redirect` возвращают `404`.

### gRPC

Для [федерации](/development-pepeunit/mechanics/federation) Nginx передаёт запросы `/pepeunit.federation.v1.Federation/` к тому же Backend через `grpc_pass` по HTTP/2. Поток `Exchange` работает в обе стороны. Ограничение размера применяется на сервере к каждому сообщению, поэтому в блоке gRPC снят лимит на весь поток.

### Таймауты передачи файлов и уведомлений

При ручной настройке сохраните отдельные правила для `/api/v1/account/export`, `/api/v1/account/import` и `/api/v1/units/{uuid}/env/override`. В шаблоне для них отключена буферизация тела запроса, чтение ответа допускает паузу до 1800 секунд.

Для ленты уведомлений предел составляет 3600 секунд. Короткий таймаут на внешнем прокси может оборвать обмен раньше.

## Nginx Reverse Proxy

### Порты Compose

Если внешний Nginx работает на том же сервере, сохраните `compose.public.yml` рядом с [основным файлом Compose](/deployment/docker/deploy).

:::warning
Пример оставляет обычный MQTT на порту 1883. Ограничьте доступ к нему сетью устройств или подключите отдельный TLS listener и укажите его порт в `PU_MQTT_PORT`.
:::

```yaml
services:
  nginx:
    ports: !override
      - "127.0.0.1:8080:80"
  emqx:
    ports: !override
      - "127.0.0.1:18083:18083"
      - "1883:1883"
```

1. Включите оба файла в `COMPOSE_FILE` для запуска, [бэкапов и восстановления](/deployment/docker/backup-update).
2. До запуска подготовьте [файл настроек](/deployment/docker/deploy#файл-настроек) с `PU_SECURE=True`.
3. Если у вас есть свои переопределения Compose, добавьте их в список файлов для этого проекта.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.public.yml
bash make_env.sh
docker compose config --quiet
docker compose up -d
```

### Настройка TLS

Перед запуском проверьте, что сертификаты выпущены на ваши домены, `PU_DOMAIN=unit.example.com` и `PU_SECURE=True`. Замените домены и пути на свои.

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name unit.example.com;
    ssl_certificate /etc/letsencrypt/live/unit.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/unit.example.com/privkey.pem;
    client_max_body_size 50m;

    location ^~ /pepeunit.federation.v1.Federation/ {
        client_max_body_size 0;
        client_body_timeout 3h;
        send_timeout 3h;
        grpc_connect_timeout 10s;
        grpc_read_timeout 3h;
        grpc_send_timeout 3h;
        grpc_socket_keepalive on;
        grpc_set_header Host $host;
        grpc_set_header X-Real-IP $remote_addr;
        grpc_set_header X-Forwarded-For $remote_addr;
        grpc_set_header X-Forwarded-Proto $scheme;
        grpc_pass grpc://127.0.0.1:8080;
    }

    location / {
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_read_timeout 3600s;
        proxy_buffering off;
        proxy_pass http://127.0.0.1:8080;
    }
}
```

1. Для перенаправления HTTP добавьте vhost порта 80 с перенаправлением на HTTPS, сохраняя нужный маршрут проверки сертификата.
2. Проверьте конфигурацию `nginx -t`, затем откройте `/api/v1/openapi.json` и `/docs` по адресу инстанса.
3. Домен должен разрешаться и открываться из контейнеров.

### Адрес доверенного прокси

1. В блоке `http` шаблона внутреннего Nginx задайте `set_real_ip_from` с адресом, с которого внешний Nginx подключается к нему, и `real_ip_header X-Forwarded-For`. При публикации порта Docker источником может быть адрес шлюза сети Compose.
2. Указывайте в `set_real_ip_from` только доверенный адрес прокси.
3. При изменении подсети `api_proxy` согласуйте статический IP контейнера Nginx и `--trusted-proxy` в команде Backend.
4. Сгенерируйте конфиг заново и проверьте адреса клиентов в логах.

### Проверка маршрутов

После успешного `nginx -t` примените изменения во внешнем Nginx. Для первой команды нужен curl с HTTP/2. Подставьте адрес инстанса и адрес веб-клиента.

```bash
ORIGIN=https://unit.example.com
curl -fsS -o /dev/null -w '%{http_code} HTTP/%{http_version}\n' --http2 "$ORIGIN/api/v1/openapi.json"
curl -i -X OPTIONS "$ORIGIN/api/v1/notifications/stream" \
  -H 'Origin: https://client.example.com' \
  -H 'Access-Control-Request-Method: GET' \
  -H 'Access-Control-Request-Headers: x-auth-token'
docker compose logs --tail=100 nginx backend
```

- Ожидайте `200 HTTP/2` для схемы и `204` с разрешением `X-Auth-Token` для запроса `OPTIONS`.
- При `405` проверьте путь через оба прокси и актуальность сгенерированного файла.

#### Опрос по gRPC

1. Для проверки gRPC запустите опрос публичного инстанса с другого сервера через [модерацию](/development-pepeunit/mechanics/federation#что-делает-admin).
2. Проверьте обновление сведений о соседе и отпечаток ключа.

Если Swagger доступен, но опрос не проходит, проверьте цепочку сертификатов, HTTP/2 на обоих прокси, `grpc_pass` и путь с завершающим `/`. Для длительного `Exchange` должны работать оба направления потока.

## Nginx One Config

Один Nginx может обслуживать TLS и маршрутизацию, если ему доступны все upstream.

1. В этом случае перенесите из штатного шаблона маршруты REST и gRPC с их типами проксирования, сохраните URI и `Host`, обработку CORS для браузера, скачивание архивов и лимиты запросов.
2. Укажите публичный адрес инстанса в `INSTANCE_URL`. [Настройка Frontend](/deployment/env-variables/frontend).

## EMQX API за HTTPS

1. Чтобы Backend обращался к API управления через внешний прокси, передайте `--mqtt-management-origin https://mqtt.example.com` в команде запуска Backend.
2. Замените `192.0.2.10` на адрес, с которого Backend обращается к прокси.
3. API и страница управления должны быть доступны только администраторам и Backend.

```nginx
server {
    listen 443 ssl;
    server_name mqtt.example.com;
    ssl_certificate /etc/letsencrypt/live/mqtt.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/mqtt.example.com/privkey.pem;

    location / {
        allow 192.0.2.10;
        deny all;
        proxy_set_header Host $host;
        proxy_pass http://127.0.0.1:18083;
    }
}
```

- Во флаге `--mqtt-auth-origin` укажите адрес Backend, доступный со стороны брокера.
- Для TLS на MQTT-подключениях устройств настройте listener брокера и схему подключения в [SDK](/developer/libraries/framework).
