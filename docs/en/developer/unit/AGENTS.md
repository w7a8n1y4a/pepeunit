# AGENTS.md — Build a Unit

Build a Unit for Pepeunit 1.8.1 using contract V1.

Server 1.8 keeps the V1 contract and Unit file formats from 1.6. Check the contract version separately from the program tag and SDK version.

For links between instances, keep using the Unit's own MQTT broker. The instances handle gRPC delivery.

## Reference files

| What to look up | Where to find it on GitLab |
| --- | --- |
| Example Unit manifest for contract version V1 | [`unit.yml` from `universal_test_unit`](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/unit.yml) · [Raw YAML](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/raw/master/unit.yml) |
| Manifest fields, constraints, and example declarations | [`unit.yml` reference](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-unit-yml.md) |
| Standard variables, topics, and defaults | [`dictionary.yml` for contract version V1](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/blob/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml) · [Raw YAML](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/raw/master/src/interface_adapters/outbound/documents/unit_manifest/v1/dictionary.yml) |
| Request and response for `POST /api/v1/manifests/validate` | [Server OpenAPI schema](https://git.pepemoss.com/pepe/pepeunit/pepeunit_server/-/raw/master/src/interface_adapters/inbound/http/openapi-v1.json) |
| Repository and device files | [Git repository structure](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-git-repo.md) · [`.env` format](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-env-json.md) · [`io_topics.yml` format](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-io-topics-yml.md) |
| Build commands for ESP32 and ESP8266 | [`AGENTS.md` in the `esp_idf_builder` repository](https://git.pepemoss.com/pepe/pepeunit/env/esp_idf_builder/-/blob/master/AGENTS.md) |
| Release asset requirements and an example publication workflow | [Release assets](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/release-assets.md) · [`.gitlab-ci.yml` from `universal_test_unit`](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/.gitlab-ci.yml) |
| Client SDK implementation requirements | [SDK `AGENTS.md` source](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/raw/master/docs/en/developer/libraries/AGENTS.md) |

## Choose an SDK

| SDK | GitLab repository | Documentation |
| --- | --- | --- |
| Python SDK | [`pepeunit_python_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client/-/blob/master/README.md) · [Getting started](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/libraries/python.md) |
| Rust SDK | [`pepeunit_rust_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client/-/blob/master/README.md) · [Getting started](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/libraries/rust.md) |
| ESP-IDF SDK | [`pepeunit_esp_idf_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client/-/blob/master/README.md) · [Getting started](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/libraries/esp-idf.md) |
| Go SDK | [`pepeunit_go_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client/-/blob/master/README.md) · [Getting started](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/libraries/go.md) |

- Run SDK examples on a dedicated test Unit. The Python and Rust examples replace stored state.
- On ESP32 check the chip and flash layout. ESP8266 requires a client for its own SDK.
- The SDK READMEs still target 1.6.0. Verify TLS settings, callback registration and restart behavior on the target platform with 1.8.
- Run the [instance test scenarios](#test-on-an-instance) on the target. Verify subscription recovery and live topic-map and `.env` updates. Pin the tested SDK revision.
- For SDK or transport changes, follow the SDK `AGENTS.md` in the reference table.

## Manifest and files

### Version and platform

- Base the root `unit.yml` (max 1 MiB) on `universal_test_unit` from the [reference table](#reference-files).
  - Set `contract_version: v1`, `search.type`, `search.name`, `search.platforms`, and `search.description`.
  - Use exact target IDs such as `esp8266`, `esp32c6`, and `linux-arm64`.

### Environment variables

- In `env`, declare user settings, types, defaults, and limits.
  - Omit standard variables supplied by `dictionary.yml`.
  - For values that allow `null`, set `nullable: true` and explain when a value is needed.
  - Mark secrets with `secret: true`. Show placeholders such as `<PASSWORD>`. Set actual values in the Unit's environment.
  - Apply limits to nested fields as well.
  - Use `enum` for booleans, a range or `enum` for numbers, `max_length` for strings, `max_items` for arrays and `extra: false` for objects.
  - Reserve `any` and `bytes` for IO.

### Inputs, outputs and examples

- In `input` and `output`, set unique names, types, size limits, codecs, QoS (`0` or `1`), and UCUM units for physical quantities.
  - Omit dictionary topics or declare them with `{}`.
  - Add optional `examples` where you can show useful commands or representative values.
  - Use a flat mapping from short, unique English labels to complete values, such as `"Get network state": {type: get_state}`.
  - Check each value against the declaration, including required fields, limits, and the IO codec.
  - On inputs, include commands a user can choose and send with the supplied values.
  - Describe commands that require a device-specific address, timestamp, or setup conditions in `docs.algorithm`.
  - Use placeholders for environment samples and keep actual secrets in the Unit's environment.

### Installation guide

- In `docs.installation`, give the first-install steps in Pepeunit.
  1. Select the tag and platform asset.
  2. Enter first-run settings.
  3. Download the asset and `.env` from **Installation**.
  4. Install and verify startup.
  - Attach any separate first-flash image to the same release. Name the installation and update files.
  - Keep build, CI, and firmware internals in developer docs.
- In `docs.algorithm`, describe the Unit's behavior. Keep `.env` and the topic cache out of Git.

### Wiring diagram

- For a physical Unit, provide a wiring diagram for the reference board at a public image URL in `docs.schema.link`.
- Use `docs.images` for other board variants.
- Show the controller and modules as they look during assembly, with wires ending at the actual pads.
- Label GPIOs, power, and ground.
- Identify any wiring that requires environment overrides.

### Manifest validation and README generation

- Work from local `unit.yml` before tagging. After publication compare the tagged file with the validated source.
  - Open the tagged manifest at `https://git.pepemoss.com/<repository-path>/-/blob/<tag>/unit.yml`.
  - Download with **Open raw** or replace `/blob/` with `/raw/`.
- Sign in to the instance. For both `/manifests` requests send the user JWT in `x-auth-token`.
- In 1.8 the saved user language determines README headings.
- Validate in **Tools → Manifest validation** (`/library/tools`).
  - Via API, send `multipart/form-data` field `file` to `POST /api/v1/manifests/validate`. Expect `200` with `[]`.
- Generate `README.md` from the validated manifest and save at the repository root.
  - Sign in and use **Tools → README generator**.
  - Via API, send multipart `file` to `POST /api/v1/manifests/readme` with a user token.
  - Repeat validation and generation after each `unit.yml` change. [README generation reference](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-readme.md).

## Startup and reconnection

- Save settings and download the complete file from **Installation**. The editor template can contain placeholders.
- Place `.env` in the working directory or persistent storage and load it at startup.
- Fetch `io_topics.yml` through the SDK. Register handlers and publish by manifest name. Handle QoS 1 duplicates safely.
- Persist settings and state across restarts.
- Enable network recovery and handle SDK errors.

### Standard commands

- Apply `EnvUpdate` live. Preserve the running tag.
  - When a new file changes the instance, obtain the UUID from the new token, fetch the map at the new origin and restore subscriptions.
- Keep using manifest names through `IOTopicsUpdate` so the SDK can change addresses.
- Handle `Reset` with a controlled restart. Report `state` and `log`.

### Networking and TLS

- Use Wi-Fi, Ethernet, another IP interface, or a gateway that handles REST and MQTT.
- Test TLS on memory-constrained hardware. Configure MQTT TLS separately from HTTPS.
  - One trusted root can cover HTTPS if it validates the required hosts. Check hostname, time, and trust chain through redirects.
  - For devices without HTTPS support, use a TLS gateway or explicitly configure HTTP on an isolated network.

## Code structure

- Use `main` or `app_main` to show how the Unit initializes, starts, and shuts down.
- Give hardware access, data processing, and state management clear module boundaries. Use the SDK for transport.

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

- See the [SDK agent guide](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/libraries/AGENTS.md#logging) for transport.

## Build and update

1. Build and test on the target. For ESP32 and ESP8266, follow the per-chip instructions in `esp_idf_builder` from the [reference table](#reference-files).
2. Tag the validated `unit.yml`. Attach a platform asset with a stable filename across releases.
   - For Python, include code, required files, and dependency metadata in ZIP, TAR, TGZ, or TAR.GZ.
   - For controllers, use an OTA- or bootloader-compatible binary.
   - Follow the `.gitlab-ci.yml` example in the reference table.
   - Verify the branch, published file or link name and publication time. Automatic selection uses publication time among releases on this branch with the specified asset name.
   - Before changing a tag manually, check `warnings` from `POST /api/v1/units/{uuid}/firmware/preview`. Test settings migration and existing links.
3. On `Update`, fetch `asset_url` and verify integrity with platform tools.
   - Stage apart from the running version. Preserve settings and data.
   - For Python, check archive paths before extraction, activate, and restart through the SDK or supervisor.
   - For OTA, write to a prepared partition and support rollback on failed startup.
4. After activation, load the latest environment and topic map, restore subscriptions, and publish the running `pu_tag_version` in `state` to confirm the update.

## Test on an instance

1. **First startup.** Sync the repository and create a Unit on a test Pepeunit 1.8.1 instance.
   - Configure its environment, start on target, and check input, output, linked Unit, `state`, and `log`.
2. **Connection recovery.** Separately interrupt Wi-Fi, cut internet with Wi-Fi up, and restart the broker.
   - After each recovery and a Unit restart, send an input command and check output.
3. **Topic map.** Change the topic map and send `IOTopicsUpdate`.
   - Check delivery on new inputs and outputs and that removed inputs stop accepting commands. Repeat after reconnection.
4. **Environment.** Change a setting and send `EnvUpdate`.
   - Verify live behavior, such as the measurement interval, and persistence after restart.
5. **Update.** Publish a second release with the same asset filename.
   - Update from the instance, interrupt the download and retry.
   - Check the installed tag in `state` and on the Unit screen.
6. **Migration.** To support migration, test one-time delivery of a complete `.env` from another instance via `EnvUpdate` on a dedicated Unit.
   - Verify that it reports `state` to the new instance after a restart.
