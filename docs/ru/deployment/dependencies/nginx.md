# Nginx

Контейнер `nginx` принимает запросы на одном порту. `make_env.sh` генерирует конфигурацию из `data/nginx/nginx.conf.template`. Сервис слушает порт 80 внутри Compose.

| Путь | Куда ведёт |
| --- | --- |
| `/` | [Веб-клиент](/deployment/dependencies/frontend) |
| `/api/v1/`, `/docs` | [Backend](/deployment/dependencies/backend). Проверьте `/docs` и `/api/v1/openapi.json` в браузере |
| `/pepeunit.federation.v1.Federation/` | Связь инстансов по gRPC через HTTP/2 |
| `/metrics`, `/api/v1/metrics`, `/api/v1/mqtt/auth` | Снаружи возвращают `404`. Мониторинг и брокер работают внутри сети |

Для публичного HTTPS и API управления EMQX см. [настройку внешнего прокси](/deployment/nginx).

## После изменения шаблона

Для работающего стека сгенерируйте файл и проверьте его синтаксис.

```bash
bash make_env.sh
docker compose exec -T nginx nginx -t
```

При успешной проверке выполните `docker compose restart nginx`.

Если Nginx перестал запускаться, посмотрите `docker compose logs --tail=100 nginx`. Проверьте, что `data/nginx/nginx.conf` существует как файл и что оба сервиса `frontend` и `backend` доступны в своих сетях.
