# Конфигурации Nginx

Веб-клиент и API используют один адрес инстанса. HTTP-интерфейсы и MQTT обслуживаются разными портами.

## Nginx Docker Compose

`make_env.sh` генерирует `data/nginx/nginx.conf` из шаблона. Nginx направляет `/` к `frontend:80`, REST API `/api/v1/` и Swagger UI `/docs` — к `pepeunit-http:5000` в отдельной сети Compose. Prometheus читает `/api/v1/metrics` напрямую внутри сети Compose. [Шаблон Nginx](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/data/nginx/nginx.conf.template)

Штатный Nginx пропускает до 30 запросов в секунду с одного IP и до 2000 запросов в секунду суммарно по основным маршрутам API. Для REST предел тела запроса составляет 50 МиБ. Nginx передаёт `X-Real-IP` по отдельной сети Compose со своего адреса `172.29.65.2`. При [запуске Backend из консоли](/deployment/dependencies/backend#запуск-из-консоли) передайте во флаге `--trusted-proxy` адрес, с которого подключается ваш прокси.

Браузер передаёт JWT пользователя в `x-auth-token`. Для запросов с другого источника Nginx обрабатывает `OPTIONS` и возвращает `204` с заголовками CORS. Для `/api/v1/notifications/stream` оставьте буферизацию выключенной. Пути `/redoc` и `/docs/oauth2-redirect` возвращают `404`.

Для [федерации](/development-pepeunit/mechanics/federation) Nginx передаёт запросы `/pepeunit.federation.v1.Federation/` к тому же Backend через `grpc_pass` по HTTP/2. Поток `Exchange` работает в обе стороны. Ограничение размера применяется на сервере к каждому сообщению, поэтому в блоке gRPC снят лимит на весь поток.

## Nginx Reverse Proxy

Если внешний Nginx работает на том же сервере, сохраните `compose.public.yml` рядом с [основным файлом Compose](/deployment/docker/deploy). Пример оставляет обычный MQTT на порту 1883. Ограничьте доступ к нему сетью устройств или подключите отдельный TLS listener и укажите его порт в `PU_MQTT_PORT`.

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

Включите оба файла в `COMPOSE_FILE` для запуска, [бэкапов и восстановления](/deployment/docker/backup-update).

```bash
export COMPOSE_FILE=docker-compose.yml:compose.public.yml
docker compose config --quiet
docker compose up -d
```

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

Для перенаправления HTTP добавьте vhost порта 80 с перенаправлением на HTTPS, сохраняя нужный маршрут проверки сертификата. Проверьте конфигурацию `nginx -t`, затем откройте `/api/v1/openapi.json` и `/docs` по адресу инстанса. Домен должен разрешаться и открываться из контейнеров.

В блоке `http` шаблона внутреннего Nginx задайте `set_real_ip_from` с адресом, с которого внешний Nginx подключается к нему, и `real_ip_header X-Forwarded-For`. При публикации порта Docker источником может быть адрес шлюза сети Compose. Сгенерируйте конфиг заново и проверьте адреса клиентов в логах.

## Nginx One Config

Один Nginx может обслуживать TLS и маршрутизацию, если ему доступны все upstream. В этом случае перенесите из штатного шаблона маршруты REST и gRPC с их типами проксирования, сохраните URI и `Host`, обработку CORS для браузера, скачивание архивов, и лимиты запросов. Укажите публичный адрес инстанса в `INSTANCE_URL`. [Настройка Frontend](/deployment/env-variables/frontend).

## EMQX API за HTTPS

Чтобы Backend обращался к API управления через внешний прокси, передайте `--mqtt-management-origin https://mqtt.example.com` в команде запуска Backend. Замените `192.0.2.10` на адрес, с которого Backend обращается к прокси. API и страница управления должны быть доступны только администраторам и Backend.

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

Во флаге `--mqtt-auth-origin` укажите адрес Backend, доступный со стороны брокера. Для TLS на MQTT-подключениях устройств настройте listener брокера и схему подключения в [SDK](/developer/libraries/framework).
