# Backend load tests

Use a separate test instance. From `pepeunit_server`, the script starts an isolated Compose project, runs both profiles, and removes the test infrastructure afterward.

```bash
bash tests/run-isolated.sh load
```

## MQTT testing

`make test-load-mqtt` runs the MQTT profile on the instance from the server environment. Test Units send messages through the broker, and the runner measures delivery and DataPipe processing.

Unit setup uses REST. The MQTT runner builds the API URL from `PU_SECURE` and `PU_DOMAIN`. The domain also participates in `Backend` token validation.

- The `load` script runs the proxy without the E2E rate limit and puts the server limiter in `observe` mode. The isolated script forwards MQTT variables from the shell environment.
- On your own test instance, account for the limits of each proxy on the path to `PU_DOMAIN`.

| Variable | Default |
| --- | --- |
| `PU_TEST_LOAD_MQTT_UNIT_COUNT` | 5000 |
| `PU_TEST_LOAD_MQTT_RPS` | 20000 messages per second |
| `PU_TEST_LOAD_MQTT_DURATION` | 120 seconds |

## REST testing

`make test-load-rest` measures authenticated GET requests for instance details, error codes, and lists. After ramp-up, the runner holds the target request rate for the full steady window.

It reports successful requests, latency, HTTP `429`, HTTP `503` from the limiter, and missed requests.

| Flag | `make test-load-rest` | Isolated run |
| --- | --- | --- |
| `--users` | 400 | 40 |
| `--spawn-rate` | 10 clients per second | 10 clients per second |
| `--duration` | 120 seconds after ramp-up | 15 seconds after ramp-up |
| `--rps` | One request per second per client | 120 requests per second total |

### Setting parameters

Command-line flags take precedence.

| Flag | Environment variable |
| --- | --- |
| `--users` | `PU_TEST_LOAD_REST_USERS` |
| `--spawn-rate` | `PU_TEST_LOAD_REST_SPAWN_RATE` |
| `--duration` | `PU_TEST_LOAD_REST_DURATION` |

- The `bash tests/run-isolated.sh load` script connects directly to the Backend and accepts additional flags.
- With `make`, pass flags in `LOAD_REST_ARGS`.

### Choosing a test instance

On a dedicated test instance, set `observe` in [instance settings](/deployment/instance-settings#rest) and restart the Backend.

- With `PU_TEST_API_E2E_OWNER_TOKEN` set, you can select the REST API address using `PU_TEST_API_E2E_BASE_URL`.
- Without an explicit token, the server looks up the active owner in its database and uses its own instance address.

## Reading the results

Record the API address, limiter mode, duration, and client count. Compare runs with matching parameters.

The manual GitLab jobs on `master` are `test:load-api` and `test:load-mqtt`.

### REST request rate

For REST, compare the target rate with completed and missed sends. Low latency with many missed sends does not demonstrate that the server sustained the target rate.

### MQTT delivery and DataPipe storage

1. For MQTT, check available connections and publishing limits in [instance settings](/deployment/instance-settings). Every Unit must be able to publish at least once. If setup fails, compare `RPS × duration` with the Unit count first.
2. Check MQTT delivery and DataPipe storage separately. If they disagree, check the retention period and buffer flush interval. The isolated profile checks ClickHouse directly.

### Example of a short REST run

On a dedicated test instance, run 20 clients at a total of 40 requests per second for 30 seconds after ramp-up.

```bash
make test-load-rest LOAD_REST_ARGS="--users 20 --spawn-rate 5 --duration 30 --rps 40"
```

Restore any rate limit settings you changed after the run.
