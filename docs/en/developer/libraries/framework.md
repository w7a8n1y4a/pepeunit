# Libraries for Units

**The SDK** reads [`.env`](/developer/files/struct-env-json), retrieves [`io_topics.yml`](/developer/files/struct-io-topics-yml), connects to MQTT and handles [standard commands](/developer/mqtt/default-mqtt-command).

**Your program** controls the hardware, handles inputs, prepares output values and chooses how to install updates.

## Choosing an SDK

| Library | Suitable for | Check on the target |
| --- | --- | --- |
| [Python](/developer/libraries/python) | Service or script using Python 3.12+ | Dependencies, archive layout and process restart |
| [Rust](/developer/libraries/rust) | Native program using Tokio | System trust store and permission to replace the executable |
| [Go](/developer/libraries/go) | Service managed with `context.Context` | Cycle shutdown and supervisor integration |
| [ESP-IDF](/developer/libraries/esp-idf) | ESP32 family firmware | Flash layout, NVS capacity and room for a second OTA image |

:::info SDK and server versions
These SDK READMEs target Pepeunit 1.6.0. Server 1.7 uses the same V1 Unit contract.

The servers handle communication between instances. The Unit continues to use its own REST API and broker.

Test the chosen revision against the target instance and pin it in your project.
:::

## First exchange

1. Create a dedicated test Unit from [universal_test_unit](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit) for the SDK examples.
   - The Python and Rust examples replace the [stored state](/developer/state-storage-unit).
2. Save the Unit environment. Download the complete file from **Installation** and put it where the SDK example expects it.
   - Configure broker TLS independently of HTTPS.
3. Start one client with this file.
   - Wait for subscription acknowledgements, check the tag in `state` and watch `output_counter` increase.
   - Send an integer to `input_counter`.
4. Set `DELAY_PUB_MSG=5`, save the settings and send `EnvUpdate`.
   - Check that the interval changes while the device is running and survives a restart.
   - Disconnect the network and verify recovery.

## Development guides

- [AGENTS.md for Units](/developer/unit/AGENTS#choose-an-sdk) lists the repositories and integration checks.
- To develop a library, save [AGENTS.md for SDKs](/developer/libraries/AGENTS) at the root of its repository.
- [How to start developing with an agent](/developer/alg-create-unit).
