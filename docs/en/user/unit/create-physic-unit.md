# Running a Unit on a device

After [creating a Unit](/user/unit/create-unit), install its program and environment on the device. The program or its library handles later updates through [instance commands](/developer/mqtt/default-mqtt-command).

## Environment variables

Open `Units` → the Unit card → `Environment variables`. Below the JSON editor, you can read the `env` section of [`unit.yml`](/developer/files/struct-unit-yml) for the selected version. When you save, validation errors identify the key, expected type, or allowed range. JSON syntax errors point to the line in the editor.

- Fill in unset required fields. Optional settings can stay unset. Leave `null` where the field allows it. Keep numbers, booleans, and objects in their JSON types.
- Tap `Save` before the first firmware download. The server validates the values, adds runtime fields, and stores the encrypted environment. The editor displays the calculated maximum length of the device file.
- `Reset` removes the saved values. Read the environment again, fill in the required fields, and save it before the next installation. [How the server builds the environment](/development-pepeunit/mechanics/alg-env).

The device reads the environment from [`.env`](/developer/files/struct-env-json). The file contains the Unit token and keys. Store it where the program expects to find it.

## Installation

The creator can open **Installation**. The selected [release asset](/developer/release-assets), `.env`, and the diagnostic MQTT topic map `io_topics.yml` appear at the top. The guide from `docs.installation` in the selected tag's `unit.yml` appears below when provided. For a development tag, run your local build. The client library fetches the current MQTT topic map when it connects.

## First start

Follow the guide in **Installation**. If the selected version provides no guide, open the project README.

Open **Overview** to see the device state and installed tag. Use **Logs** and the [input and output cards](/user/unit/io) for troubleshooting. If the device remains offline, check the addresses in `.env` and whether the device can reach HTTP and MQTT from its network.
