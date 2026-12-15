# AGENTS.md — Build a Unit

Create a Unit program or firmware for Pepeunit 1.6.0 using contract version V1. Build it for the target platform, declare its inputs and outputs in `unit.yml`, and prepare a release asset that the instance can use for installations and updates.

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
| Python SDK | [`pepeunit_python_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client/-/blob/master/README.md) |
| Rust SDK | [`pepeunit_rust_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client/-/blob/master/README.md) |
| ESP-IDF SDK | [`pepeunit_esp_idf_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client/-/blob/master/README.md) |
| Go SDK | [`pepeunit_go_client`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client) | [`README.md`](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client/-/blob/master/README.md) |

Verify the chosen SDK revision on the target platform using the [instance test scenarios](#test-on-an-instance). Confirm that the SDK restores subscriptions and applies topic map and `.env` changes at runtime. Pin the revision after testing. If you need to extend the SDK or implement the transport in the Unit project, use the SDK `AGENTS.md` from the reference table.

## Manifest and files

Start with `unit.yml` from `universal_test_unit` in the [reference table](#reference-files). Put your manifest at the root of the Unit repository. Set `contract_version: v1` and supply the required `search.type`, `search.name`, `search.platforms`, and `search.description` fields. Use specific build target identifiers such as `esp8266`, `esp32c6`, and `linux-arm64`. The manifest limit is 1 MiB.

- In `env`, describe the Unit's user settings, types, defaults, and constraints. The server adds the standard variables and their defaults from `dictionary.yml`, so omit them from `env`. If a setting can stay `null`, declare `nullable: true` and explain when it needs a value. Mark secrets with `secret: true`, use placeholders such as `<PASSWORD>` in examples, and keep actual values in the Unit's environment.
- In `input` and `output`, declare unique names, types, size limits, codecs, and the required QoS (`0` or `1`). Use UCUM units for physical quantities. Omit standard topics from `dictionary.yml` or refer to them with `{}`.
- In `docs.installation`, describe first-time installation through Pepeunit in a few steps. Explain how to select the tag and the asset for the platform, enter first-run settings, download the asset and `.env` from **Installation**, install the program, and verify startup. If initial flashing requires a separate image, attach it to the same release and name the files for first installation and updates. Keep build steps, CI, and firmware internals in the developer documentation.
- In `docs.algorithm`, describe how the Unit works. Exclude `.env` and the local topic cache from Git.

To get the published manifest URL, open the Unit repository in GitLab, select the Git tag for the version you are testing, and open the root `unit.yml`. The file view URL has the form `https://git.pepemoss.com/<repository-path>/-/blob/<tag>/unit.yml`. To download the YAML, choose **Open raw** or replace `/blob/` with `/raw/` in the URL. Use your local `unit.yml` before publishing the tag.

Upload the file in **Manifest validation** on the **Tools** page (`/library/tools`) of a Pepeunit 1.6.0 instance. To validate through the API, send the file in the `file` field of a `multipart/form-data` request to `POST /api/v1/manifests/validate`. A valid manifest returns `200` with an empty array `[]`.

Always generate `README.md` from the validated `unit.yml`. Sign in to the instance, open **Tools → README generator**, and save the generated file at the repository root. Through the API, send the validated file in the multipart `file` field of `POST /api/v1/manifests/readme` with a user token. Repeat validation and generation after every change to `unit.yml`. [README generation reference](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/files/struct-readme.md).

## Startup and reconnection

On first startup, load the Unit's `.env` into its working directory or persistent storage. Fetch `io_topics.yml` through the SDK. Register handlers by manifest input name and publish by manifest output name. Persist the settings and application state needed to resume operation. Make QoS 1 handlers safe for duplicate delivery.

Enable network recovery and handle SDK errors. On `EnvUpdate`, apply the application settings provided by the SDK at runtime, such as a new measurement interval. On `IOTopicsUpdate`, keep using the manifest names for inputs and outputs so the SDK can change their addresses at runtime. Support a controlled restart on `Reset` and report `state` and `log`.

You can use Ethernet, another IP interface, or an external gateway in place of Wi-Fi. An external gateway handles REST and MQTT on the Unit's behalf. For memory-constrained controllers, test TLS on the target hardware. A single trusted root certificate can cover HTTPS when it validates the required hosts. Verify hostnames, time, and the chain of trust, including for downloads that follow redirects. If the device cannot use HTTPS, provide a TLS gateway or explicitly deploy it in an isolated network configured for HTTP. Configure MQTT TLS separately.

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

See the [SDK agent guide](https://git.pepemoss.com/pepe/pepeunit/pepeunit/-/blob/master/docs/en/developer/libraries/AGENTS.md#logging) for transport implementation.

## Build and update

Build and test the program on the target platform. For ESP32 and ESP8266, open `AGENTS.md` in the `esp_idf_builder` repository from the [reference table](#reference-files) and follow the section for your chip.

1. Create a Git tag containing the validated `unit.yml`. Attach the asset for the target platform to the release. For Python, package the program, required files, and dependency information in ZIP, TAR, TGZ, or TAR.GZ format. For a controller, prepare a binary compatible with its OTA mechanism or bootloader. Keep the asset filename consistent across releases for that platform. See `.gitlab-ci.yml` in the reference table for a publishing example.
2. On `Update`, download the file from `asset_url`, verify its integrity using platform facilities, and stage the installation apart from the running version. Preserve the Unit's settings and data. For a Python archive, check paths before extraction, activate the files, and restart the process through the SDK or a supervisor. For OTA, write the firmware to a prepared partition and provide a rollback path if startup fails.
3. After successful activation, load the latest environment and topic map, restore subscriptions, and publish the running version's `pu_tag_version` in `state`. The server uses that report to confirm the update.

## Test on an instance

Synchronize the repository and create a Unit on a test Pepeunit 1.6.0 instance. Set its environment and start the program on the target device. Check the input, output, linked Unit, state, and logs.

1. Interrupt Wi-Fi. In separate tests, cut internet access while Wi-Fi stays connected and restart the broker. After each recovery, send a command to the input and receive data from the output. Repeat the check after restarting the Unit.
2. Send `IOTopicsUpdate` after changing the topic map on the instance. Confirm that the command arrives at the new address, that publications go to the new output, and that the removed input stops accepting commands. Check those addresses again after reconnecting.
3. Change an application setting in the environment and send `EnvUpdate`. Confirm that the device changes its behavior while running, for example by measuring at the new interval. Make sure the setting persists after a restart.
4. Publish a second release with the same asset filename and test installation from the instance, including an interrupted download and retry. Compare the installed tag in `state` and on the Unit screen.
