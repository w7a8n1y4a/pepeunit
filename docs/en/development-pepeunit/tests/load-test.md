# Backend load tests

Use a separate test instance. From `pepeunit_server`, the script starts an isolated Compose project, runs both profiles, and removes the test infrastructure afterward.

```bash
bash tests/run-isolated.sh load
```

## MQTT testing

`make test-load-mqtt` runs the MQTT profile on the instance from the server environment. Test Units send messages through the broker, and the runner measures delivery and DataPipe processing. The isolated script forwards MQTT variables from the shell environment.

Unit setup and storage verification use REST. On a separate test instance, use the direct Backend URL and `observe` mode for these requests, as with the REST profile.

| Variable | Default |
| --- | --- |
| `PU_TEST_LOAD_MQTT_UNIT_COUNT` | 5000 |
| `PU_TEST_LOAD_MQTT_RPS` | 20000 messages per second |
| `PU_TEST_LOAD_MQTT_DURATION` | 120 seconds |

## REST testing

`make test-load-rest` measures authenticated GET requests for instance details, error codes, and lists. After ramp-up, the runner holds the target request rate for the full steady window. It reports successful requests, latency, HTTP `429`, HTTP `503` from the limiter, and missed requests.

| Flag | `make test-load-rest` | Isolated run |
| --- | --- | --- |
| `--users` | 400 | 40 |
| `--spawn-rate` | 10 clients per second | 10 clients per second |
| `--duration` | 120 seconds after ramp-up | 15 seconds after ramp-up |
| `--rps` | One request per second per client | 120 requests per second total |

The isolated script sets `observe` mode and connects directly to the Backend. Pass flags after `bash tests/run-isolated.sh load`. On a separate test instance, set that mode in [instance settings](/deployment/instance-settings#rest), restart the Backend, and set `PU_TEST_API_E2E_BASE_URL` to its direct API URL. When running through `make`, pass the flags in `LOAD_REST_ARGS`.
