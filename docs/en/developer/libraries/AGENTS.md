# AGENTS.md — Build a Unit SDK

Build an SDK that connects an application or controller to Pepeunit 1.6.0 over REST and MQTT. Implement contract version V1, declared as `contract_version: v1` in `unit.yml`. Let the application start and stop the client, handle inputs by name, publish to outputs, and receive notifications about configuration changes and errors. Use platform adapters for restarts, application installation, and system metrics.

## Reference files

| What to look up | Where to find it on GitLab |
| --- | --- |
| Standard variables and topics, types, limits, and defaults | [`dictionary.yml` for contract version V1](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml) · [Raw YAML](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/raw/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml) |
| Manifest fields and an example Unit | [`unit.yml` reference](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-unit-yml.md) · [Raw `unit.yml` from `universal_test_unit`](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/raw/master/unit.yml) |
| REST methods, parameters, and responses | [Server OpenAPI schema](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/raw/master/src/interface_adapters/inbound/http/openapi-v1.json) |
| Unit file formats | [`.env`](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-env-json.md) · [`io_topics.yml`](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-io-topics-yml.md) |
| MQTT codecs, commands, state, and logs | [Message formats](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/mqtt/struct-topic-messages.md) · [Standard commands](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/mqtt/default-mqtt-command.md) · [`state` and `log`](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/mqtt/state-mqtt-send.md) |
| Release asset delivery on `Update` | [Installation files](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-archive-update.md) |
| Build commands for an ESP32 or ESP8266 test project | [`AGENTS.md` in the `esp_idf_builder` repository](https://git.pepemoss.com/pepe/pepeunit/env/esp_idf_builder/-/blob/master/AGENTS.md) |

Check REST against `/docs` or `/api/v1/openapi.json` on a Pepeunit 1.6.0 instance. On a microcontroller, you can implement the `dictionary.yml` rules in code and parse only the runtime `.env` and `io_topics.yml` files. Document any stricter limits the target platform imposes.

## REST and storage

Build the base URL from `PU_HTTP_TYPE://PU_DOMAIN/api/v1`. Get the Unit UUID from the `uuid` field in the payload of the `PU_AUTH_TOKEN` JWT of type `Unit`. Send the token in `X-Auth-Token` on instance requests. For a release asset, use `Authorization: Bearer <PU_AUTH_TOKEN>` when its URL matches the instance scheme, host, and port. Strip credentials when downloading from or following a redirect to a different origin.

| Method and path relative to `/api/v1` | Purpose |
| --- | --- |
| `GET /units/{uuid}/env` with `Accept: text/plain` | Typed environment variables in UTF-8 dotenv format |
| `GET /units/{uuid}/env/max-size` | `{"max_chars":N}` gives the calculated maximum in Unicode code points. Enforce a byte limit separately |
| `GET /units/{uuid}/topics` | `io_topics.yml` with `version: 1` and `input` and `output` sections. Each named entry contains `topic` and an optional `qos` |
| `GET /units/{uuid}/firmware` | The tag selected by the server in `uuid` and `tag_name`. Store the installed tag locally |
| `GET /units/{uuid}/firmware/asset?repository_tag_uuid=…&asset_name=…` | Release asset or redirect. Use the full `asset_url` from the `Update` command |
| `GET /units/{uuid}/storage`, `PUT /units/{uuid}/storage` | Read the JSON string or replace it entirely with `{"state":"…"}`. A write returns `204`. An empty string clears storage. `pu_instance_cipher_max_length` sets the character limit |
| `GET /unit-io?output_uuid=…`, `GET /units?unit_io_uuids=…` | Look up linked inputs by the UUID of your output (`unit_ios`) and find their Units by the input UUIDs (`units`). Honor `limit` and `offset` |

On a platform with a filesystem, store `.env` alongside the application. Use equivalent persistent storage on a controller. Split `NAME=value` lines at the first `=`. Preserve numbers, booleans, and `null`. Handle JSON escaping in double-quoted strings and backslash and apostrophe escaping in single-quoted JSON arrays and objects. Validate size, UTF-8, and required values before applying a configuration. Write updates through a temporary file or a storage transaction. Protect `PU_AUTH_TOKEN`, `PU_SECRET_KEY`, and `PU_ENCRYPT_KEY` in files and logs.

Fetch the topic map on startup, on reconnect, and on `IOTopicsUpdate`. Keep it in memory or use a local cache keyed to the instance and Unit. If a fetch fails, keep the last valid map and retry. Set limits on file sizes, MQTT packets, queues, and logs. Use timeouts and return HTTP, MQTT, and parsing errors to the caller. Application-level HTTP errors include `error_code` and `detail`.

## MQTT and reconnection

- Connect to `PU_MQTT_HOST:PU_MQTT_PORT` with `PU_AUTH_TOKEN` as the username and an empty password. Honor `PU_MQTT_KEEPALIVE` and `PU_MQTT_PING_INTERVAL`. Configure broker TLS separately from `PU_HTTP_TYPE`.
- Subscribe to the exact addresses in `input` and publish to the exact addresses in `output`. Each `<domain>/<UnitIO UUID>` address contains the UUID of its input or output. Use `qos` from the map. It defaults to `0` and also supports `1`. Handle duplicate delivery at QoS 1. Clear the `retain` flag on outgoing messages.
- Encode payloads according to `unit.yml`. Use UTF-8 JSON for `json`, strings for `utf8`, and bytes for `raw`. The map supplies addresses and QoS. For `selected-link`, publish a `{"input_uuid":"…","data":…}` JSON object to your output. The server selects the destination and applies the transformations defined by the link contract.
- Check whether the instance or broker is reachable independently of the network interface. Reconnect on startup, after loss of Wi-Fi or internet access, and after a broker restart. Use a bounded delay between attempts. After `CONNACK`, restore all subscriptions from the current map. Treat the client as ready after successful `SUBACK` responses. When retries are exhausted, report the error to the application or invoke the configured restart mechanism.

## Apply configuration and topic changes at runtime

- On `EnvUpdate`, download and validate `.env` while preserving the installed `PU_TAG_VERSION`. Apply new values such as the state reporting interval and log settings to the running client. Pass application setting changes to an application callback. If the broker address, token, or session settings change, reconnect using the new settings and restore subscriptions. On failure, keep the last working configuration and report the error.
- On `IOTopicsUpdate`, download and validate `io_topics.yml`. Apply the map while the client is running. Subscribe to added inputs, apply QoS changes, unsubscribe from removed inputs, and switch publication addresses. Keep handlers registered by input name. If some changes fail, restore subscriptions and publication addresses from the last working map and retry the request.

## Standard topics for contract version V1

Read their addresses from the topic map. All five inputs accept JSON with a `command` field and use QoS 1. Deduplicate commands to prevent repeat installations or overlapping restarts.

| Input / command | Action |
| --- | --- |
| `update` / `Update` | Validate `pu_tag_version`, `asset_url`, and `asset_name`. Download the file to temporary storage and pass it to the installation adapter. Fetch the environment for the new version and verify that its tag matches the command. Persist the local `PU_TAG_VERSION` after successful installation and activate the program |
| `env_update` / `EnvUpdate` | Fetch and apply the environment to the running client |
| `io_topics_update` / `IOTopicsUpdate` | Fetch and apply the topic map to the running client |
| `log_sync` / `LogSync` | Send buffered log entries through `log` |
| `reset` / `Reset` | Restart the device or process. If the application manages the restart, signal it to restart |

Publish JSON to `state` on startup and at intervals set by `PU_STATE_SEND_INTERVAL`. Send a nonempty `pu_tag_version` for the version actually installed. The server uses it to confirm the update. Include available `time`, `memory`, `network`, and `cpu` fields using the dictionary's units. The dictionary defaults to QoS 0 for `state` and `log`.

## Memory use

Size buffers and set queue limits to fit the supported device with the least available RAM. Account for peak memory use when the application and SDK run together. Verify supported operations under load on that device.

## Logging

Write plain console lines in the form `1234 ms INFO wifi: message`. Use monotonic time since startup in milliseconds, the full uppercase level, a short component name, and a message. Apply `PU_MIN_LOG_LEVEL` to both console and MQTT logs. The V1 dictionary defaults to `Info`.

| Level | Record |
| --- | --- |
| `Debug` | Each received input with its manifest name and payload size. Keep individual packet, publish, and subscription traces here |
| `Info` | Startup, network readiness, and outcomes of standard commands from the V1 dictionary. Keep these records sparse |
| `Warning` | Recovered failures or degraded operation |
| `Error` | Failed operations, loss of broker connection or Wi-Fi |
| `Critical` | A fault or operation that stops or restarts the Unit |

Record safe metadata only. Keep secrets, credentials, and message payloads out of both logs. Honor `PU_MAX_LOG_LENGTH` with a bounded buffer and cap pending command work. Send buffered records after MQTT subscriptions are restored and on `LogSync` (`log_sync`).

On MQTT `log`, send a nonempty JSON array with `level` in title case, `text` prefixed with the component, and optional RFC 3339 `create_datetime` when the clock is synchronized. Limit each `text` to 4096 bytes. Use the QoS from the topic map.

Use the same logging conventions in [the Unit](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/unit/AGENTS.md#logging).

## Verification

When extending an existing SDK, verify each scenario on the target platform. Test the observable result of each command handler.

- In a runnable example with one input and one output, verify typed `.env` values, size limits, both QoS levels, and all standard commands. Interrupt the connection and restart the broker, then confirm delivery in both directions.
- Change the topic map at runtime. Confirm delivery at new addresses with the new QoS and make sure the removed addresses stop receiving messages. Repeat the check after reconnecting.
- Change a `.env` setting with a visible effect at runtime, such as `PU_STATE_SEND_INTERVAL`. Check the actual reporting interval. Separately verify that changing transport settings triggers reconnect and that an invalid `.env` leaves the working settings in place.
- Interrupt a download or installation and verify that a working program is still available. Confirm a successful update using the tag the device reports in `state`.

For microcontroller testing, build for the target chip. For ESP32 and ESP8266, open `AGENTS.md` in the `esp_idf_builder` repository from the reference table.
