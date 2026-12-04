# Backend load tests

Use a separate test instance. From `pepeunit_server`, the script starts an isolated Compose project, runs both profiles, and removes the test infrastructure afterward.

```bash
bash tests/run-isolated.sh load
```

## MQTT testing

`make test-load-mqtt` runs the MQTT profile on the instance from the server environment. Test Units send messages through the broker, and the runner measures delivery and DataPipe processing. The isolated script forwards MQTT variables from the shell environment.

| Variable | Default |
| --- | --- |
| `PU_TEST_LOAD_MQTT_UNIT_COUNT` | 5000 |
| `PU_TEST_LOAD_MQTT_RPS` | 20000 messages per second |
| `PU_TEST_LOAD_MQTT_DURATION` | 120 seconds |

## REST testing

`make test-load-rest` measures public API GET requests. The runner ramps up clients, reads the instance profile and lists, and reports ramp-up and steady-state metrics.

| Variable | Default |
| --- | --- |
| `PU_TEST_LOAD_REST_USERS` | 400 |
| `PU_TEST_LOAD_REST_SPAWN_RATE` | 10 clients per second |
| `PU_TEST_LOAD_REST_DURATION` | 120 seconds |

The isolated script uses 40 REST clients, 10 new clients per second, and 15 seconds. For a separately configured test instance, pass the flags as `LOAD_REST_ARGS='--users 40 --spawn-rate 10 --duration 15'`.
