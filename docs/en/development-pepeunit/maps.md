# All Pepeunit repositories

## Core repositories
Purpose | Lang | Work | Issue | Stack
-- | -- | -- | -- | --
Client | `Dart`, `md` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit) | [GitHub](https://github.com/w7a8n1y4a/pepeunit) | `Flutter`, `go_router`
Deploy | `Python`, `Bash` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_deploy) | `Docker`, `Docker Compose`
Server | `Rust` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_server) | `Axum`, `Tokio`, `SQLx`, `reqwest`, `rumqttc`

## Libraries

[AGENTS.md for Units](/developer/unit/AGENTS#choose-an-sdk) lists the SDK repositories and explains how to test a revision against version V1 of the contract.

Purpose | Lang | Installation | Work | Issue | Stack
-- | -- | -- | -- | -- | --
Client Python | `Python` | [Python SDK](/developer/libraries/python) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_python_client) | `Paho-mqtt`, `httpx`
Client Rust | `Rust` | [Rust SDK](/developer/libraries/rust) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client) | — | `Tokio`, `reqwest`, `rumqttc`

## Infrastructure Units

These are ordinary Units used to test the platform itself.

Purpose | Lang | Work | Issue | Stack
-- | -- | -- | -- | --
Integration Tests | `YAML`, `Markdown` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit) | - | -
Load Tests | `json` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_load_unit) | - | -
Public Platform Tests | - | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/gitlab_unit_pub_test) | [GitHub](https://github.com/w7a8n1y4a/github_unit_pub_test) | -
Private Platform Tests | - | `do it yourself` | `do it yourself` | -

:::info
Private test repositories are not published in Pepeunit: create your own and specify them in `PU_TEST_API_E2E_PRIVATE_REPO_JSON`, see [integration tests](/development-pepeunit/tests/integration-test#integration-test-variables).
:::
