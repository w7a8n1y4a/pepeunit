# ESP-IDF

The [Pepeunit component](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client) targets the ESP32 family with modern ESP-IDF.

ESP8266 requires a client for its own SDK. [Build guide](https://git.pepemoss.com/pepe/pepeunit/env/esp_idf_builder/-/blob/master/AGENTS.md).

## ESP32-C6 example

1. Create a [test Unit](/developer/libraries/framework), set `PUC_WIFI_SSID` and `PUC_WIFI_PASS` and save. Download the complete file to `examples/basic/.env` in the component repository.
2. Check the board, serial port and flash layout. The [example](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client/-/tree/master/examples/basic) assumes 4 MiB of flash.
3. Connect the test board. The Makefile runs ESP-IDF tools in Docker. Substitute the correct chip and port.

:::warning Before flashing
`make install` writes the firmware and erases the environment staging area. Back up any data you need before flashing.
:::

```bash
cd examples/basic
make build CHIP=esp32c6
make install CHIP=esp32c6 PORT=/dev/ttyACM0
make monitor PORT=/dev/ttyACM0
```

### Checking the board

1. After the board obtains an address and the broker acknowledges subscriptions, check `output_counter`.
2. Change `DELAY_PUB_MSG` and send `EnvUpdate`.
3. Verify that the setting survives a power cycle.

## Your firmware

1. Put the SDK under `components/pepeunit_esp_idf_client`.
2. Declare `REQUIRES pepeunit_esp_idf_client` in the application component and include `pu_client.h`.
3. Start with `PU_CLIENT_CONFIG_DEFAULT()`, then call `pu_client_create` and `pu_client_start`.

### Networking and configuration

- If the application owns networking, set `manage_wifi = false` and start the client after connecting.
- Enable the ESP certificate bundle for HTTPS. Set `mqtt_tls` separately for the broker.
- Provision the initial environment with `pu_storage_nvs_provision_env`.
- Check byte sizes. The SDK defaults to 16 KiB for `.env` and 32 KiB for the topic map.

**Data exchange**

- Handle inputs in `callbacks.on_input` and settings in `callbacks.on_config_reloaded`.
- Publish by name with `pu_client_publish_to_topics` or `pu_client_publish_to_topics_bin`.

### OTA updates

- For built-in OTA, prepare two application partitions and publish an application image.
- The new firmware should confirm successful startup. The example does this after connecting to MQTT.

For existing firmware, follow its own instructions and partition layout, as in [wifi_relay](https://git.pepemoss.com/pepe/pepeunit/units/esp_idf/wifi_relay/-/blob/master/unit.yml).
