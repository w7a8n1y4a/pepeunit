# Python

The [Python SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client/-/blob/master/README.md) requires Python 3.12 or later.

## Running the example

1. Check out the library and prepare a [test Unit](/developer/libraries/framework).
2. Save its environment as `example/.env`.
3. On Linux or macOS run these commands from the library root.

```bash
python -m venv .venv
.venv/bin/python -m pip install .
.venv/bin/python example/basic.py
```

The [basic.py example](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client/-/blob/master/example/basic.py) publishes a counter on a timer and writes `example/log.ndjson`.

On Windows use `.venv\Scripts\python.exe`.

## Handling an input

Your program can echo the received integer to an output. Put `.env` in the program's working directory.

:::warning Message loops
Avoid linking the output back to the same input, which would create a message loop.
:::

```python
from pepeunit_client import PepeunitClient

unit = PepeunitClient(
    env_file_path=".env",
    log_file_path="log.ndjson",
    enable_mqtt=True,
)

def handle_input(client, message):
    if client.io_topics.input_name(message.topic) == "input_counter":
        try:
            value = int(message.payload)
        except ValueError:
            client.logger.warning("Invalid counter")
            return
        client.publish_to_topics("output_counter", value, codec="json")

unit.set_mqtt_input_handler(handle_input)
unit.connect()
try:
    unit.run_main_cycle()
finally:
    unit.disconnect()
```

### Main cycle and publishing

- `run_main_cycle()` blocks the calling thread.
- Register periodic work with `set_output_handler` before starting.
- Call `stop_main_cycle()` to stop.

| Payload | Parameter |
| --- | --- |
| Python value | `codec="json"` |
| Text | `codec="utf8"` |
| Bytes | `codec="raw"` |
| Pre-encoded payload | Omit `codec` |

### Runtime changes

- Read current values from `client.settings` after `EnvUpdate`. Use `set_env_update_handler` to reconfigure an application timer.
- For MQTT over TLS, pass a configured `ssl.SSLContext` as `mqtt_tls`.
- The built-in `Update` handler installs ZIP, TAR, TGZ and TAR.GZ archives.
- Register `set_custom_update_handler` for another installation layout. Check the version after restarting.

[AGENTS.md for Units](/developer/unit/AGENTS) · [Release assets](/developer/release-assets).
