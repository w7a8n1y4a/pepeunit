# Integration and API E2E tests

In server 1.6, Rust integration tests exercise storage and providers. API E2E tests exercise a running instance over REST and MQTT. Both are under `src/tests` in `pepeunit_server`.

## Running from the console

Run these commands from the server checkout. The script creates an isolated Compose project and removes its temporary containers and volumes after each run.

```bash
make test-integration
bash tests/run-isolated.sh api-e2e
```

After the deployment stage, GitLab runs the module, integration, and isolated API E2E suites from the pipeline's existing server image. To reuse a local image, run `bash tests/run-isolated.sh ci --image IMAGE`. The launcher removes its Compose resources and retains the supplied image.

To run API E2E against a separate, preconfigured test instance, use `make test-api-e2e` from matching server sources. The suite removes its prior test data. By default, the server CLI uses the active `Owner` from the configured database. To connect explicitly, provide both test tokens and the API URL through the variables below.

The `Tests` command in instance management starts API E2E in the background. The result arrives as an `IntegrationTests` notification. `GET /instance` exposes the summary in `state.integration_tests_*`.

## What is checked

| Suite | Coverage |
| --- | --- |
| `src/tests/integration` | PostgreSQL, Redis, ClickHouse, Git revisions, environment generation, DataPipe writes, metrics, Telegram, and test launcher |
| `src/tests/api_e2e` | Registration and sign-in, Repos and Units, release assets and versions, MQTT and IO contracts, DataPipe, permissions, peer polling, and operations |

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

## Flags and coverage

Some cases are skipped when flags or fixture repositories are unavailable. `--case` selects scenarios by a substring, `--require-case` requires a named scenario to run, and `--require-all` disallows skips for selected cases. This example uses a separate Compose project.

```bash
bash tests/run-isolated.sh api-e2e --case mqtt_to_data_pipe_storage
make test-coverage
```

`make test-coverage` combines module, integration, and API E2E coverage. It builds an instrumented executable and writes reports to `target/coverage/`. The matching GitLab coverage job runs on demand.
