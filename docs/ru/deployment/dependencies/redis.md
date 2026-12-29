# Redis

Контейнер `redis` обслуживает временные данные Backend и правила доступа EMQX. [Резервная копия](/deployment/docker/backup-update) содержит долговременные данные в PostgreSQL и ClickHouse.

Redis хранит одноразовые коды входа и привязки Telegram, поток живых уведомлений и правила MQTT. Backend создаёт и обновляет правила, а брокер проверяет их при публикации и подписке.

Настройте `PU_REDIS_URL` и `PU_MQTT_REDIS_AUTH_URL` на одну и ту же базу с адресами, доступными соответствующим контейнерам. [Окружение Backend](/deployment/env-variables/backend#базы-данных).

## Проверка памяти и подключения

В Compose заданы `maxmemory 256mb`, `noeviction` и `maxclients 1024`.

```bash
docker compose exec -T redis redis-cli PING
docker compose exec -T redis redis-cli INFO memory
```

Ответ `PONG` подтверждает доступность Redis. При ошибках записи проверьте данные `INFO memory`. При нехватке памяти политика `noeviction` отклоняет новые записи.

:::warning
Очистка Redis нарушит работу активных правил MQTT и одноразовых кодов.
:::
