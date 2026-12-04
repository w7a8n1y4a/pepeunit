# Интеграционные тесты и API E2E

В сервере 1.6 интеграционные тесты Rust проверяют взаимодействие с хранилищами и провайдерами. API E2E проверяет инстанс через реальные REST и MQTT. Обе группы используют код из `src/tests` репозитория `pepeunit_server`.

## Запуск из консоли

Запустите из каталога сервера. Для каждой команды скрипт создаёт свой проект Compose и удаляет временные контейнеры и тома после завершения.

```bash
make test-integration
bash tests/run-isolated.sh api-e2e
```

Для запуска API E2E на отдельном уже настроенном тестовом инстансе используйте `make test-api-e2e` из исходников той же версии. Прогон удаляет данные своих предыдущих запусков. В серверном CLI по умолчанию используется активный `Owner` настроенной базы. Иначе передайте оба тестовых токена и URL API через переменные из таблицы.

Команда `Тесты` в меню управления инстансом запускает API E2E в фоне. Итог приходит в уведомлении `IntegrationTests`. Краткий статус виден в `GET /instances/current` в полях `state.integration_tests_*`.

## Что проверяется

| Набор | Область |
| --- | --- |
| `src/tests/integration` | Хранилища PostgreSQL, Redis и ClickHouse, Git-ревизии, окружение, запись DataPipe, метрики, Telegram и запуск тестов |
| `src/tests/api_e2e` | Регистрация и вход, Repo и Unit, архивы и версии, MQTT и контракты IO, DataPipe, права, Grafana, опрос соседнего инстанса и операции |

## Переменные интеграционного тестирования

| Переменная | Назначение |
| --- | --- |
| `PU_TEST_API_E2E_BASE_URL` | URL тестового API до `/pepeunit/api/v1` включительно |
| `PU_TEST_API_E2E_OWNER_TOKEN`, `PU_TEST_API_E2E_BACKEND_TOKEN` | Пара токенов тестового инстанса при явном подключении из CLI |
| `PU_TEST_API_E2E_CLEAR_DATA_AFTER_RUN` | Очистка после прогона. По умолчанию включена |
| `PU_TEST_API_E2E_UNIVERSAL_REPO_URL` | Адрес репозитория тестового Unit |
| `PU_TEST_API_E2E_GITHUB_PUBLIC_REPO_URL`, `PU_TEST_API_E2E_GITLAB_PUBLIC_REPO_URL` | Публичные тестовые репозитории хостингов |
| `PU_TEST_API_E2E_PRIVATE_REPO_JSON` | JSON с массивом `data`, записи с `link`, `platform`, `username`, `pat_token`. Платформа `Github` или `Gitlab` |
| `PU_TEST_API_E2E_COMPILED_REPO_JSON` | Настройки тестового скомпилированного релиза, включая `url`, `git_platform`, `branch`, `tag`, `tagged_commit`, `untagged_commit`, `firmware_platform` и `asset_url` |

`tests/compose.yaml` задаёт инфраструктуру контейнеров. Параметры внешних репозиториев для скрипта передавайте через окружение оболочки.

## Флаги и покрытие

Часть сценариев пропускается, если нет нужных флагов или тестовых репозиториев. `--case` отбирает сценарии по вхождению в имя, `--require-case` требует прохождения конкретного сценария, `--require-all` запрещает пропуски выбранных. Пример для отдельного проекта Compose.

```bash
bash tests/run-isolated.sh api-e2e --case mqtt_to_data_pipe_storage
make test-coverage
```

`make test-coverage` объединяет данные модульных, интеграционных и API E2E сценариев. Отчёты сохраняются в `target/coverage/`.
