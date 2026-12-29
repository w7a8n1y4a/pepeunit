# AGENTS.md — Build a Unit SDK

- Target Pepeunit 1.7.0 over REST and MQTT. Implement contract version V1 (`contract_version: v1` in `unit.yml`).
- Expose client start and stop, input handlers by name, and output publication.
- Notify the app of configuration changes and errors. Use platform adapters for restart, installation, and system metrics.

Server 1.7 keeps the V1 contract and Unit file formats from 1.6. Check the contract version separately from the program tag and SDK version.

For links between instances, keep using the Unit's own MQTT broker. The instances handle gRPC delivery.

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

- Check REST against `/docs` or `/api/v1/openapi.json` on a Pepeunit 1.7.0 instance.
- On microcontrollers, implement `dictionary.yml` rules in code if needed. Parse the runtime `.env` and `io_topics.yml`. Document tighter platform limits.

## REST and storage

- Base URL — `PU_HTTP_TYPE://PU_DOMAIN/api/v1`. Unit UUID — the `uuid` claim in the `PU_AUTH_TOKEN` JWT of type `Unit`.
- Send `PU_AUTH_TOKEN` in `X-Auth-Token` on instance REST API requests.
- Send `Authorization: Bearer <PU_AUTH_TOKEN>` for assets only when the scheme, host, and port match the instance.
- Strip credentials on cross-origin downloads and redirects.

| Method and path relative to `/api/v1` | Purpose |
| --- | --- |
| `GET /units/{uuid}/env` with `Accept: text/plain` | Typed UTF-8 dotenv |
| `GET /units/{uuid}/env/max-size` | `{"max_chars":N}` in Unicode code points. Enforce a separate byte limit |
| `GET /units/{uuid}/topics` | `io_topics.yml` with `version: 1` and `input` and `output` sections. Each named entry has `topic` and optional `qos` |
| `GET /units/{uuid}/firmware` | Selected tag in `uuid` and `tag_name`. Store the installed tag locally |
| `GET /units/{uuid}/firmware/asset?repository_tag_uuid=…&asset_name=…` | Release asset or redirect. Use the full `asset_url` from `Update` |
| `GET /units/{uuid}/storage`, `PUT /units/{uuid}/storage` | Read the JSON string. Replace it with `{"state":"…"}`. A write returns `204`. An empty string clears storage. `pu_instance_cipher_max_length` limits characters |
| `GET /unit-io?output_uuid=…`, `GET /units?unit_io_uuids=…` | Find `unit_ios` by your output UUID, then `units` by their input UUIDs. Honor `limit` and `offset` |

### Unit access in 1.7

- In 1.7 avoid probing `GET /api/v1`. That route was removed.
- The `/instance`, `/error-codes` and icon endpoints require an account JWT.
- Check Unit access by requesting its topic map or selected version.
- Filtering by the Unit's output UUID returns accessible linked local inputs.
  - With a Unit token on 1.7, expect `uuid`, `type`, `topic_name`, `unit_uuid` and `creator_uuid` in each `unit_ios` entry.
  - Accept missing state, errors and DataPipe settings.
  - For `selected-link` use the input UUID from the agreed link.

### Reading the environment

- Always download the device environment format. In 1.7 `text/x-dotenv` serves the creator's template.
- Avoid probing `/env` for connectivity because a request with the Unit token can consume a one-time migration file.
- Store `.env` alongside the app or in the controller's persistent storage.
- Split `NAME=value` at the first `=`. Preserve numbers, booleans, and `null`.
- Handle JSON escaping in double-quoted strings. Handle backslash and apostrophe escaping in single-quoted JSON arrays and objects.
- Validate size, UTF-8, and required values before applying. Write via a temporary file or transaction.
- Protect `PU_AUTH_TOKEN`, `PU_SECRET_KEY`, and `PU_ENCRYPT_KEY` in files and logs.

### Topic map and error handling

- Fetch the map on startup, reconnect, and `IOTopicsUpdate`.
- Cache the map in memory or local storage by instance and Unit.
- On failure, keep the last valid map and retry.
- Bound file sizes and MQTT packets. Set timeouts.
- Return HTTP, MQTT, and parse errors. Application HTTP errors include `error_code` and `detail`.

## MQTT and reconnection

- Broker — `PU_MQTT_HOST:PU_MQTT_PORT`. Username — `PU_AUTH_TOKEN`. Password — empty.
- Honor `PU_MQTT_KEEPALIVE` and `PU_MQTT_PING_INTERVAL`. Configure broker TLS separately from `PU_HTTP_TYPE`.
- Subscribe to exact `input` addresses. Publish to exact `output` addresses. Each `<domain>/<UnitIO UUID>` identifies its input or output.
- Use map QoS (`0` by default, `1` supported). Handle QoS 1 duplicates. Publish without `retain`.
- Use `unit.yml` codecs. `json` for UTF-8 JSON, `utf8` for strings, `raw` for bytes.
- For `selected-link`, publish `{"input_uuid":"…","data":…}` to your output. The server selects the destination and transforms data per the link contract.

### Restoring subscriptions

- Check instance and broker reachability separately from network interface state.
- Connect on startup. Reconnect after Wi-Fi, internet, or broker connection loss with a bounded retry delay.
- Restore all current subscriptions after `CONNACK`. Treat the client as ready after successful `SUBACK` responses.
- When retries are exhausted, report the error or use the configured restart mechanism.

## Apply configuration and topic changes at runtime

### EnvUpdate

1. Fetch and validate `.env`. Preserve the installed `PU_TAG_VERSION`.
2. Apply new values, including reporting and log settings, at runtime. Pass app changes to its callback.
3. On broker, token, or session changes, reconnect and restore subscriptions.
4. On failure, keep the last working configuration and report the error.

#### Moving to another instance in 1.7

The creator uploads the new instance's complete `.env` for the same tag to the old instance. The first environment request with the Unit token consumes the file.

1. Check size and format and stage the file before switching.
2. Rebuild the REST client for the new origin and JWT, extract the new UUID and fetch the map from the new instance.
3. Keep the old Unit's cache separate, restore subscriptions and publish `state`.
4. Allow the creator to upload the file again if the transfer fails.

### IOTopicsUpdate

1. Fetch and validate `io_topics.yml`. Apply it at runtime.
2. Subscribe to added inputs, apply new QoS, unsubscribe from removed inputs, and switch output addresses.
3. Keep handlers registered by input name.
4. On partial failure, restore subscriptions and output addresses from the working map. Retry.

## Standard topics for contract version V1

- Read addresses from the map. All five inputs accept JSON with `command` and use QoS 1.
- Deduplicate commands to prevent repeat installations or overlapping restarts.

| Input / command | Action |
| --- | --- |
| `update` / `Update` | Validate `pu_tag_version`, `asset_url`, and `asset_name`. Download to temporary storage and pass the file to the installer. Fetch the new environment and match its tag to the command. Persist `PU_TAG_VERSION` after installation succeeds and activate the program |
| `env_update` / `EnvUpdate` | Fetch and apply the running client's environment |
| `io_topics_update` / `IOTopicsUpdate` | Fetch and apply the running client's topic map |
| `log_sync` / `LogSync` | Send buffered entries through `log` |
| `reset` / `Reset` | Restart the device or process. Signal the application if it manages restarts |

### Version confirmation and state

- Publish JSON to `state` on startup and at `PU_STATE_SEND_INTERVAL`.
- Report the nonempty installed `pu_tag_version`. The server uses it to confirm the update.
- Include available `time`, `memory`, `network`, and `cpu` in dictionary units. Default QoS for `state` and `log` is 0.

## Code structure

- Give transport, configuration storage, and command processing clear boundaries. Make ownership of tasks, connections, and buffers explicit.
- Keep the SDK example's initialization, startup, and shutdown in its entry point.

## Memory use

- Size buffers and queues for the supported device with the least available RAM.
- Account for peak RAM use by the Unit and SDK together. Test under load on that device.

## Logging

- Write plain text as `1234 ms INFO wifi: message`. Monotonic milliseconds since startup, full uppercase level, short component name, message.
- Console and MQTT threshold — `PU_MIN_LOG_LEVEL`. Default — `Info`.

| Level | Record |
| --- | --- |
| `Debug` | Manifest input name and size per message. Packets, publications, and subscriptions |
| `Info` | Startup, network readiness, and V1 command outcomes. Keep entries sparse |
| `Warning` | Recovery or degraded operation |
| `Error` | Failed operations, broker or Wi-Fi loss |
| `Critical` | Fault or operation that stops or restarts the Unit |

- Record safe metadata only. Keep secrets, credentials, and payloads out of logs.
- Bound the command queue. Limit log history with `PU_MAX_LOG_LENGTH`.
- Send buffered entries after restoring subscriptions and on `LogSync` (`log_sync`).
- Send a nonempty JSON array to `log` with map QoS.
- Use title-case `level` and component-prefixed `text` (max 4096 bytes).
- With a synchronized clock, optionally add RFC 3339 `create_datetime`.

Use the same logging conventions in [the Unit](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/unit/AGENTS.md#logging).

## Verification

### Startup and connectivity

- Run an example with one input and one output on the target. For ESP32 and ESP8266, use the `AGENTS.md` in the table.
- Check typed `.env`, size limits, both QoS levels, and each command's observable result.
- Drop the connection. Restart the broker. Verify delivery both ways after recovery.
- Change the map. Check the new addresses and QoS, and confirm removed addresses stop receiving messages. Repeat after reconnecting.

### Updates and migration

- Check `PU_STATE_SEND_INTERVAL` changes, reconnect after transport changes, and preservation of working settings on invalid `.env`.
- Check that interrupted downloads and installs preserve a working program. After updating, check the tag in `state`.
- Check an empty string, `"123"`, a number, `null`, nested JSON, an apostrophe and a backslash in the file. Compare the character limit with the actual UTF-8 byte count.
- Move a test Unit between instances. Check the new UUID, absence of publications to old addresses, restart after migration and network loss during one-time file delivery.
- If the SDK supports both server versions, repeat shared V1 checks on 1.6 and 1.7. Record the versions, platform and outcome of each scenario.
