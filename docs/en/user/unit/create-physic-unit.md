# Running a Unit on a device

After [creating a Unit](/user/unit/create-unit), install its program and environment on the device. The program or its library handles later updates through [instance commands](/developer/mqtt/default-mqtt-command).

## Environment variables

Open `Units` → the Unit card → `Environment variables`. The JSON editor shows all settings declared in the `env` section of [`unit.yml`](/developer/files/struct-unit-yml) for the selected version. The repository README explains each field and how to start the Unit.

- Fill in unset required fields. Optional settings can stay unset. Leave `null` where the field allows it. Keep numbers, booleans, and objects in their JSON types.
- Tap `Save` before the first firmware download. The server validates the values, adds runtime fields, and stores the encrypted environment. The editor displays the calculated maximum length of the device file.
- `Reset` removes the saved values. Read the environment again, fill in the required fields, and save it before the next installation. [How the server builds the environment](/development-pepeunit/mechanics/alg-env).

The device reads the environment from [`.env`](/developer/files/struct-env-json). The file contains the Unit token and keys. Store it where the program expects to find it.

## Unit files

In **Control → Unit files**, download `.env` and `io_topics.yml`. For a development tag, run your local build with these files. If the tag has a selected [release asset](/developer/release-assets), download it from the same menu and follow the project's installation instructions. The client library fetches the MQTT topic map when it connects.

## First start

Follow the project README. A script needs its interpreter and dependencies. A microcontroller needs firmware and an upload method for that board.

Open `Information` to see the device state and installed tag. Use `Logs` and the [input and output cards](/user/unit/io) for troubleshooting. If the device remains offline, check the addresses in `.env` and whether the device can reach HTTP and MQTT from its network.
