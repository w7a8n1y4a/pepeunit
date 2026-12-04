# Конфигурации Nginx

Веб-клиент, API и Grafana используют один адрес инстанса. HTTP-интерфейсы и MQTT обслуживаются разными портами.

## Nginx Docker Compose

`make_env.py` генерирует `data/nginx/nginx.conf` из шаблона. Маршруты ведут к `frontend:80` для `/`, к `backend:5000` для `/pepeunit` и к `grafana:3000` для `/grafana/`. Префикс Backend передаётся целиком, в том числе для `/pepeunit/docs` и `/pepeunit/api/v1`. Статические файлы и пути приложения обслуживает контейнер `frontend`. [Шаблон Nginx](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/data/nginx/nginx.conf.template)

## Nginx Reverse Proxy

Если внешний Nginx работает на том же сервере, сохраните `compose.public.yml` рядом с [файлами Compose](/deployment/docker/deploy#файл-compose-для-16). Пример оставляет обычный MQTT на порту 1883. Ограничьте доступ к нему сетью устройств или подключите отдельный TLS listener и укажите его порт в `PU_MQTT_PORT`.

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

Включите третий файл в значение `COMPOSE_FILE` для запуска, [бэкапов и восстановления](/deployment/docker/backup-update).

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml:compose.public.yml
docker compose config --quiet
docker compose up -d
```

Перед запуском проверьте, что сертификаты выпущены на ваши домены, `PU_DOMAIN=unit.example.com` и `PU_SECURE=True`. Замените домены и пути на свои.

```nginx
server {
    listen 443 ssl;
    server_name unit.example.com;
    ssl_certificate /etc/letsencrypt/live/unit.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/unit.example.com/privkey.pem;
    client_max_body_size 50m;

    location / {
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_read_timeout 3600s;
        proxy_buffering off;
        proxy_pass http://127.0.0.1:8080;
    }
}
```

Для перенаправления HTTP добавьте vhost порта 80 с перенаправлением на HTTPS, сохраняя нужный маршрут проверки сертификата. Проверьте конфигурацию `nginx -t`, затем проверьте `/pepeunit/api/v1/instances/current`, Swagger и `/grafana/` с адреса инстанса. Домен должен разрешаться и открываться из контейнеров.

## Nginx One Config

Один Nginx может обслуживать TLS и маршрутизацию, если он доступен к каждому upstream. В этом случае перенесите маршруты из штатного шаблона, сохраните URI и `Host`, обработку CORS для браузера, скачивание архивов, лимиты запросов и доступ к `/grafana/`. Web-клиент должен видеть `INSTANCE_URL` с публичным URL API. [Настройка Frontend](/deployment/env-variables/frontend).

## EMQX API за HTTPS

При `PU_MQTT_SECURE=True` Backend подключается к API управления по `https://PU_MQTT_HOST`, на 443. В примере `PU_MQTT_HOST=mqtt.example.com`. Замените `192.0.2.10` на адрес, с которого Backend обращается к внешнему прокси. API и страница управления должны быть доступны только администраторам и Backend.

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

Брокер обращается к API авторизации Pepeunit по адресу инстанса. Включение HTTPS для API управления не настраивает TLS для MQTT-подключений устройств. Проверьте схему подключения в используемом [SDK](/developer/libraries/framework).
