# Unit libraries

Use the Python or Rust SDK to connect a device to Pepeunit. The installation guides specify the SDK revisions. [Python](/developer/libraries/python) · [Rust](/developer/libraries/rust)

## Connect a device

1. Copy the Unit's [`.env`](/developer/files/struct-env-json) from **Control → Unit files** to the device.
2. On connect, the SDK fetches [`io_topics.yml`](/developer/files/struct-io-topics-yml) over REST, connects over MQTT, and subscribes to inputs. The application addresses inputs and outputs by name from `unit.yml`.
3. Register an incoming-message handler and an optional periodic output handler. The library uses the advertised QoS and restores subscriptions on reconnect.
4. For custom asset installation, set an `Update` handler. Python and Rust SDKs can extract release archives and handle [system commands](/developer/mqtt/default-mqtt-command).

The SDKs also provide [Unit Storage](/developer/state-storage-unit), REST link queries, [state and log reporting](/developer/mqtt/state-mqtt-send), and AES-GCM utilities for application data.

## Local logs

`log.ndjson` contains one JSON object per line. The client constructor takes the file path. `PU_MAX_LOG_LENGTH` controls the local log length in supported SDKs. The [`log_sync`](/developer/mqtt/default-mqtt-command#log-sync) command requests the device to send its saved records to the server.

```json
{"create_datetime":"2026-12-04T10:00:00Z","level":"Info","text":"MQTT connected"}
```
