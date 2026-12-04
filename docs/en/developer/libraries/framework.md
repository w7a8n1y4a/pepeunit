# Unit libraries

The [Python](/developer/libraries/python) and [Rust](/developer/libraries/rust) SDKs support the Pepeunit 1.6 protocol. Package versions are maintained independently of the server version. The installation instructions pin revisions that read the current format.

## Connect a device

1. Copy the Unit's [`.env`](/developer/files/struct-env-json) from its firmware archive to the device.
2. On connect, the SDK fetches [`io_topics.yml`](/developer/files/struct-io-topics-yml) over REST, connects over MQTT, and subscribes to inputs. The application addresses inputs and outputs by name from `unit.yml`.
3. Register an incoming-message handler and an optional periodic output handler. The library uses the advertised QoS and restores subscriptions on reconnect.
4. To install compiled firmware, set an `Update` handler for your device platform. The SDKs can extract source firmware archives and handle [system commands](/developer/mqtt/default-mqtt-command).

The SDKs also provide [Unit Storage](/developer/state-storage-unit), REST link queries, [state and log reporting](/developer/mqtt/state-mqtt-send), and AES-GCM utilities for application data.

## Local logs

`log.ndjson` contains one JSON object per line. The client constructor takes the file path. `PU_MAX_LOG_LENGTH` controls the local log length in supported SDKs. The [`log_sync`](/developer/mqtt/default-mqtt-command#log-sync) command requests the device to send its saved records to the server.

```json
{"create_datetime":"2026-12-04T10:00:00Z","level":"Info","text":"MQTT connected"}
```

## Older SDKs

The checked revisions of [Go](/developer/libraries/golang), [MicroPython](/developer/libraries/micropython), and [ESP-IDF](/developer/libraries/esp-idf) use the 1.5 contract. See the [migration guide](/developer/migration-1-6) for porting them to 1.6.
