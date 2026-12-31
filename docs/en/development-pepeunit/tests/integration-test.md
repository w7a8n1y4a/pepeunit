# Integration and API E2E tests

In server 1.8, Rust integration tests exercise storage and providers. API E2E tests exercise a running instance over REST and MQTT. Both are under `src/tests` in `pepeunit_server`.

## Running from the console

### Isolated run

Run these commands from the server checkout. The script creates an isolated Compose project and removes its temporary containers and volumes after each run.

```bash
make test-integration
bash tests/run-isolated.sh api-e2e
```

### GitLab jobs

These jobs run on branches. Creating a tag does not rerun this test matrix.

- GitLab jobs `test:unit` and `test:integration` use the current pipeline image.
- On `master`, `test:api-e2e` checks the running dev container's image before running the suite inside it.
- The manual jobs `test:load-api` and `test:load-mqtt` start [load tests](/development-pepeunit/tests/load-test).

### Local run with an existing image

To run unit, integration, and API E2E tests in one command, replace `IMAGE` with the name of your image.

```bash
bash tests/run-isolated.sh ci --image IMAGE
```

The launcher removes its Compose resources and retains the supplied image.

### API E2E on a configured instance

:::warning
The suite removes its prior test data.
:::

To run API E2E against a separate, preconfigured test instance, use `make test-api-e2e` from matching server sources.

- By default, the server CLI uses the active `Owner` from the configured database.
- To connect explicitly, provide both test tokens and the API URL through the variables below.

### Running from the app

The instance `Owner` starts API E2E from the Tests action. The suite runs in the background.

- The `IntegrationTests` notification carries the report.
- `GET /instance` returns the latest status in `state.integration_tests_*`.

## What is checked

| Suite | Scope |
| --- | --- |
| `src/tests/integration` | PostgreSQL, Redis, ClickHouse, Git revisions, environment generation, DataPipe writes, metrics, Telegram, and test launcher |
| `src/tests/api_e2e` | Registration and sign-in, Repos and Units, release assets and versions, MQTT and IO contracts, DataPipe, permissions, peer polling, and operations |

### Billing and calibration

Integration tests in `src/tests/integration/backend_storage/billing.rs` check that the server settles each hour once and applies a single spending cap across both balances. The tests in `ethereum.rs` check deposit attribution before and after a wallet change.

Use a disposable instance for end-to-end checks. The first command covers owner actions, registration, balances and wallet proof replay. The second runs calibration with actual MQTT delivery and DataPipe writes. A normal run skips calibration unless explicitly selected.

```bash
bash tests/run-isolated.sh api-e2e --case billing_
bash tests/run-isolated.sh api-e2e --case calibration
```

Use the same pricing settings when comparing [cost formulas](/development-pepeunit/mechanics/billing) with [API responses](/development-pepeunit/mechanics/api#billing).

## Integration test variables

| Variable | Purpose |
| --- | --- |
| `PU_TEST_API_E2E_BASE_URL` | Test API base URL ending in `/api/v1` |
| `PU_TEST_API_E2E_OWNER_TOKEN`, `PU_TEST_API_E2E_BACKEND_TOKEN` | Test instance token pair for an explicit CLI target |
| `PU_TEST_API_E2E_CLEAR_DATA_AFTER_RUN` | Cleanup after the run. Enabled by default |
| `PU_TEST_API_E2E_UNIVERSAL_REPO_URL` | Test Unit repository URL |
| `PU_TEST_API_E2E_GITHUB_PUBLIC_REPO_URL`, `PU_TEST_API_E2E_GITLAB_PUBLIC_REPO_URL` | Public test repositories on the two hosting platforms |
| `PU_TEST_API_E2E_PRIVATE_REPO_JSON` | JSON with a `data` array of `link`, `platform`, `username`, and `pat_token` entries. The platform is `Github` or `Gitlab` |
| `PU_TEST_API_E2E_ASSET_REPO_JSON` | Release fixture with `url`, `git_platform`, `branch`, `tag`, `asset`, and `required_env` |

`tests/compose.yaml` defines the infrastructure. Pass external repository settings in the shell environment for the script.

## Scenario selection

Some cases are skipped when flags or fixture repositories are unavailable.

| Flag | Effect |
| --- | --- |
| `--case` | Selects scenarios by a substring of the name |
| `--require-case` | Requires the named scenario to pass |
| `--require-all` | Disallows skips for selected cases |

This example uses a separate Compose project.

```bash
bash tests/run-isolated.sh api-e2e --case mqtt_to_data_pipe_storage
```

## Investigating a single failure

Choose one of the following runs.

### Isolated Compose project

The isolated run below uses separate databases and `tests/data/nginx.conf`.

```bash
bash tests/run-isolated.sh api-e2e --case unit_lifecycle_and_configuration_files --case unit_and_io_permissions --require-all
```

:::tip
If Docker cannot allocate a subnet automatically, pass an unused range with `--subnet CIDR` before the first `--case`.
:::

### Configured test instance

Use `API_E2E_ARGS` to rerun a single case.

```bash
make test-api-e2e API_E2E_ARGS="--case unit_and_io_permissions --require-all"
```

### Reading the report

| Report entry | What to check |
| --- | --- |
| `FAILED` | Find the first operation and its expected status. Use `request_id` to find the server response in the log. If cleanup failed, check `DELETE /maintenance/test-data` before rerunning |
| `SKIPPED` | Read the reason. Testing a firmware asset requires a configured tag with a release file. Cases that change the entire instance require isolation |
| `429` | Check the test API address and both proxy logs. An in-app run uses the instance scheme and domain. A request may reach both an external Nginx and the Compose proxy before the server sees it |
| Local exchange test | The launcher starts a second instance with its own key and broker for `federation_exchange_with_local_instance`. This case requires both servers |

The success rate counts executed checks. Skipped and unstarted cases are excluded. For example, 19 passes and one failure give 95% regardless of the number of skipped cases.

### Request limits and HTTP 429

The standard Compose proxy allows 30 API requests per second per IP with burst capacity. The main sequence of E2E requests uses a 50 ms interval.

- The runner allows up to three retries on a temporary Nginx `429`.
- If the server limiter rejects a request in `enforce` mode, the runner respects `Retry-After`.
- A case that expects a `429` receives it immediately.
- Persistent failures still fail the test.

In the isolated `api-e2e` and `ci` profiles, `tests/api-limits.yaml` mounts `tests/data/api-limits.conf` into Nginx. Load measurement uses a separate profile.
