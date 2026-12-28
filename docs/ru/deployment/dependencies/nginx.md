# Nginx

Контейнер `nginx` принимает запросы на одном порту. Путь `/` ведёт к [веб-клиенту](/deployment/dependencies/frontend), `/api/v1/` и `/docs` — к [Backend](/deployment/dependencies/backend). Для связи инстансов Nginx передаёт `/pepeunit.federation.v1.Federation/` по gRPC через HTTP/2.

`make_env.sh` генерирует конфигурацию из `data/nginx/nginx.conf.template`. Сервис слушает порт 80 внутри Compose. Для публичного HTTPS и API управления EMQX см. [настройку внешнего прокси](/deployment/nginx).
