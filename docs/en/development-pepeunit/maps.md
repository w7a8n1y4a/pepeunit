# All Pepeunit repositories

## Core repositories
Project | Language | Source | Mirror | Stack
-- | -- | -- | -- | --
Client | `Dart`, `md` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit) | [GitHub](https://github.com/w7a8n1y4a/pepeunit) | `Flutter`, `go_router`
Deploy | `Bash` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_deploy) | `Docker`, `Docker Compose`
Server | `Rust` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_server) | `Axum`, `Tokio`, `SQLx`, `reqwest`, `rumqttc`

## Libraries

[AGENTS.md for Units](/developer/unit/AGENTS#choose-an-sdk) lists the SDK repositories and explains how to test a revision against version V1 of the contract.

Project | Language | Guide | Source | Mirror | Stack
-- | -- | -- | -- | -- | --
Client Python | `Python` | [Python SDK](/developer/libraries/python) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client) | [GitHub](https://github.com/w7a8n1y4a/pepeunit_python_client) | `Paho-mqtt`, `httpx`
Client Rust | `Rust` | [Rust SDK](/developer/libraries/rust) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client) | — | `Tokio`, `reqwest`, `rumqttc`
Client Go | `Go` | [Go SDK](/developer/libraries/go) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client) | — | Go
Client ESP-IDF | `C` | [ESP-IDF SDK](/developer/libraries/esp-idf) | [GitLab](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client) | — | ESP-IDF

## Infrastructure Units

These are ordinary Units used to test the platform itself.

Project | Language | Source | Mirror | Stack
-- | -- | -- | -- | --
Integration Tests | `YAML`, `Markdown` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit) | - | -
Load Tests | `json` | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/universal_load_unit) | - | -
Public Platform Tests | - | [GitLab](https://git.pepemoss.com/pepe/pepeunit/units/gitlab_unit_pub_test) | [GitHub](https://github.com/w7a8n1y4a/github_unit_pub_test) | -
Private Platform Tests | - | Your own repository | Your own repository | -

:::info
Pepeunit keeps private test repositories unpublished.

1. Create your own private test repositories.
2. Set `PU_TEST_API_E2E_PRIVATE_REPO_JSON` with their credentials. See the [integration test variables](/development-pepeunit/tests/integration-test#integration-test-variables) for the format.
:::

## Where to find an implementation

| Question | Starting point |
| --- | --- |
| Which screen calls a method | Open `lib/main.dart` in the client, the corresponding feature in `lib/features/`, then the adapter in `lib/api/` |
| How the server processes a request | Start at `src/frameworks/http/routes.rs`. An inbound adapter parses the request, `src/use_cases/` checks permissions and runs the operation, and `src/entities/` contains domain rules |
| How two servers negotiate a link | `src/interface_adapters/federation/federation.proto` defines messages and RPCs. The [federation guide](/development-pepeunit/mechanics/federation) explains their order |
| How configuration is assembled | In Deploy, `.env.local.example` and `.env.global.example` are templates. `make_env.sh` prepares settings for `docker-compose.yml` and `backup.sh` saves the instance state |

### Compatibility checklist

Before changing a device integration, check three things.

1. Which program tag the Unit uses.
2. Which SDK version the program uses. The server and SDK can have different versions.
3. Whether the [repository layout](/developer/files/struct-git-repo) matches the contract.
