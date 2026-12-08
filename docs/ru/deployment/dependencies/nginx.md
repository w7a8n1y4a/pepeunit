# Nginx

Контейнер `nginx` даёт единый HTTP-вход в Compose. Он направляет `/` к [веб-клиенту](/deployment/dependencies/frontend), `/api/v1`, `/docs` и `/redoc` к [Backend](/deployment/dependencies/backend), а `/grafana/` к [Grafana](/deployment/dependencies/grafana).

`make_env.py` генерирует конфигурацию из `data/nginx/nginx.conf.template`. Сервис слушает порт 80 внутри Compose. Для публичного HTTPS и API управления EMQX см. [настройку внешнего прокси](/deployment/nginx).
