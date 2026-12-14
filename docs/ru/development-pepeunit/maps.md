# Все репозитории Pepeunit

## Основные репозитории
Purpose | Lang | Work | Issue | Stack
-- | -- | -- | -- | --
Client | `Dart`, `md` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit) | [GitHub](https://github.com/w7a8n1y4a/pepeunit) | `Flutter`, `go_router`
Deploy | `Python`, `Bash` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_deploy) | `Docker`, `Docker Compose`
Server | `Rust` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_server) | `Axum`, `Tokio`, `SQLx`, `reqwest`, `rumqttc`

## Библиотеки

Репозитории SDK и порядок проверки выбранной ревизии с контрактом версии V1 перечислены в [AGENTS.md для Unit](/developer/unit/AGENTS#выбор-sdk).

Purpose | Lang | Installation | Work | Issue | Stack
-- | -- | -- | -- | -- | --
Client Python | `Python` | [Python SDK](/developer/libraries/python) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_python_client) | `Paho-mqtt`, `httpx`
Client Rust | `Rust` | [Rust SDK](/developer/libraries/rust) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client) | — | `Tokio`, `reqwest`, `rumqttc`

## Инфраструктурные Unit

Это обычные Unit, на которых проверяется сама платформа.

Purpose | Lang | Work | Issue | Stack
-- | -- | -- | -- | --
Integration Tests | `YAML`, `Markdown` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit) | - | -
Load Tests | `json` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_load_unit) | - | -
Public Platform Tests | - | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/gitlab_unit_pub_test) | [GitHub](https://github.com/w7a8n1y4a/github_unit_pub_test) | -
Private Platform Tests | - | `do it yourself` | `do it yourself` | -

:::info
Приватные тестовые репозитории в Pepeunit не публикуются: создайте свои и укажите их в `PU_TEST_API_E2E_PRIVATE_REPO_JSON`, см. [интеграционные тесты](/development-pepeunit/tests/integration-test#переменные-интеграционного-тестирования).
:::
