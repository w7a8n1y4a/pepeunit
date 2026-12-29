# Все репозитории Pepeunit

## Основные репозитории
Проект | Язык | Исходники | Зеркало | Технологии
-- | -- | -- | -- | --
Client | `Dart`, `md` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit) | [GitHub](https://github.com/w7a8n1y4a/pepeunit) | `Flutter`, `go_router`
Deploy | `Bash` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_deploy) | `Docker`, `Docker Compose`
Server | `Rust` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_server) | `Axum`, `Tokio`, `SQLx`, `reqwest`, `rumqttc`

## Библиотеки

Репозитории SDK и порядок проверки выбранной ревизии с контрактом версии V1 перечислены в [AGENTS.md для Unit](/developer/unit/AGENTS#выбор-sdk).

Проект | Язык | Руководство | Исходники | Зеркало | Технологии
-- | -- | -- | -- | -- | --
Client Python | `Python` | [Python SDK](/developer/libraries/python) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_python_client) | `Paho-mqtt`, `httpx`
Client Rust | `Rust` | [Rust SDK](/developer/libraries/rust) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client) | — | `Tokio`, `reqwest`, `rumqttc`
Client Go | `Go` | [Go SDK](/developer/libraries/go) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client) | — | Go
Client ESP-IDF | `C` | [ESP-IDF SDK](/developer/libraries/esp-idf) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client) | — | ESP-IDF

## Инфраструктурные Unit

Это обычные Unit, на которых проверяется сама платформа.

Проект | Язык | Исходники | Зеркало | Технологии
-- | -- | -- | -- | --
Integration Tests | `YAML`, `Markdown` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit) | - | -
Load Tests | `json` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_load_unit) | - | -
Public Platform Tests | - | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/gitlab_unit_pub_test) | [GitHub](https://github.com/w7a8n1y4a/github_unit_pub_test) | -
Private Platform Tests | - | Свой репозиторий | Свой репозиторий | -

:::info
Приватные тестовые репозитории в Pepeunit не публикуются.

1. Создайте свои тестовые репозитории.
2. Укажите реквизиты в `PU_TEST_API_E2E_PRIVATE_REPO_JSON`. Формат приведён в [описании интеграционных тестов](/development-pepeunit/tests/integration-test#переменные-интеграционного-тестирования).
:::

## Где искать реализацию

| Вопрос | Отправная точка |
| --- | --- |
| На каком экране вызывается метод | В клиенте откройте `lib/main.dart`, затем соответствующий раздел `lib/features/` и адаптер `lib/api/` |
| Как запрос проходит через сервер | Начните с `src/frameworks/http/routes.rs`. Входной адаптер разбирает запрос, `src/use_cases/` проверяет права и выполняет операцию, `src/entities/` содержит предметные правила |
| Как серверы договариваются о связи | В `src/interface_adapters/federation/federation.proto` описаны сообщения и RPC. [Протокол обмена](/development-pepeunit/mechanics/federation) объясняет последовательность |
| Где собираются настройки | В Deploy файлы `.env.local.example` и `.env.global.example` служат образцами. `make_env.sh` готовит конфигурацию для `docker-compose.yml`, `backup.sh` сохраняет состояние |

### Проверка совместимости

Перед изменением интеграции сверьте три пункта.

1. Какой тег программы выбран у аппарата.
2. Какую версию SDK использует программа. Она может отличаться от версии сервера.
3. Соответствуют ли файлы репозитория [контракту](/developer/files/struct-git-repo).
