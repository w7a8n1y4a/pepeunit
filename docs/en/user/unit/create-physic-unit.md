# Running a Unit on a device

After [creating a Unit](/user/unit/create-unit), install its program and environment on the device. The program or its library handles later updates through [instance commands](/developer/mqtt/default-mqtt-command).

## Environment variables

Open `Units` → the Unit card → `Environment variables`. The Unit creator can edit the environment as JSON. Custom fields are declared in the `env` section of [`unit.yml`](/developer/files/struct-unit-yml). The repository README explains each field and how to start the Unit.

- Fill in required fields that have no default in the manifest. Keep numbers, booleans, and objects in their JSON types.
- Tap `Save` before the first firmware download. The server validates the values, adds runtime fields, and stores the encrypted environment. The editor displays the calculated maximum length of the device file.
- `Reset` removes the saved values. Read the environment again, fill in the required fields, and save it before the next installation. [How the server builds the environment](/development-pepeunit/mechanics/alg-env).

The device reads the environment from [`.env`](/developer/files/struct-env-json). The file contains the Unit token and keys. Store it where the program expects to find it.

## Device files

Open `Control unit` → `Program files`.

### Interpreted Unit

Download `ZIP`, `TAR`, or `TGZ`. Place the program and the `.env` file from the archive as instructed in the repository.

### Compiled Unit

Download the [build for your device](/developer/release-assets) from `Platforms`. Extract `.env` from the `ZIP`, `TAR`, or `TGZ` archive and place it where the program can read it.

The client library fetches [`io_topics.yml`](/developer/files/struct-io-topics-yml) at startup. The `MQTT topics` cell downloads the current map for troubleshooting and manual configuration. [Archive contents](/developer/files/struct-archive-update).

## First start

Follow the project README. A script needs its interpreter and dependencies. A microcontroller needs firmware and an upload method for that board.

Open `Information` to see the device state and installed commit. Use `Logs` and the [input and output cards](/user/unit/io) for troubleshooting. If the device remains offline, check the addresses in `.env` and whether the device can reach HTTP and MQTT from its network.
