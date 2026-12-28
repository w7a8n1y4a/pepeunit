# Running a Unit on a device

After [creating a Unit](/user/unit/create-unit), install its program and environment on the device. The program or its library handles later updates through [instance commands](/developer/mqtt/default-mqtt-command).

## Environment variables

Open **Units** → the Unit card → **Environment variables**. Fill in the required fields in the selected tag's `.env` template. Write one `KEY=value` per line. The first `=` separates the key from the value. The editor does not accept the entire environment as a JSON object.

This example shows several value types. Use the variable names from your own template.

```dotenv
LABEL=
ROOM="Room #2"
CODE="123"
INTERVAL=30
ENABLED=true
LIMIT=null
PINS='[4,5]'
SENSOR='{"offset":2,"range":[0,100]}'
```

- `LABEL=` sets an empty string.
- Use double quotes around strings with spaces or special characters. They also preserve the string type of values such as `"123"`.
- Leave numbers, `true`, `false`, and `null` unquoted. Use `null` only where the manifest allows it.
- Write arrays and objects as compact JSON inside single quotes.
- Only the editor allows blank lines and full-line comments starting with `#`.

Select **Save**. The client checks the syntax and points to any line with an error. The server checks keys, types, and constraints against the manifest, adds runtime fields, and stores the encrypted environment. The editor shows the calculated maximum length of the device file.

**Reset** clears the saved values on the instance and reloads the template. Fill in the required fields again and save before installation. [How the server builds the environment](/development-pepeunit/mechanics/alg-env).

## Installation

In **Installation**, the creator can download the selected [release asset](/developer/release-assets), the complete, validated [`.env`](/developer/files/struct-env-json), and the diagnostic MQTT topic map `io_topics.yml`. The `.env` file contains the Unit token and keys. Keep it where the program expects it and do not share it.

The guide from `docs.installation` in the selected tag's `unit.yml` appears below when provided. For a development tag, run your local build. The client library fetches the current MQTT topic map when it connects.

## First start

Follow the guide in **Installation**. If the selected version provides no guide, open the project README.

Open **Overview** to see the device state and installed tag. Use **Logs** and the [input and output cards](/user/unit/io) for troubleshooting. If the device remains offline, check the addresses in `.env` and whether the device can reach HTTP and MQTT from its network.

## Move to another instance

1. On the new instance, open **Installation** for this Unit and download the complete `.env`. Keep the file unchanged. The editor template, blank lines, and comments are invalid for a move.
2. On the original instance, open **Installation** → **Move to another instance** → **Upload .env**. The file is validated on upload.
3. Once validation succeeds, select **Send EnvUpdate**. The Unit receives the uploaded file once, the next time it requests its environment. Until then, you can select **Cancel delivery**.
4. Wait for the Unit's first report on the new instance to confirm the move.
