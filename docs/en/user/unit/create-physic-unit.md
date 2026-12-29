# Running a Unit on a device

After [creating a Unit](/user/unit/create-unit), install its program and environment on the device.

The program or its library handles later updates through [instance commands](/developer/mqtt/default-mqtt-command).

## Environment variables

1. Open **Units** → the Unit card → **Environment variables**.
2. Fill in the required fields in the selected tag's `.env` template.
3. Write one `KEY=value` per line. The first `=` separates the key from the value.

The editor does not accept the entire environment as a JSON object.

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

### Keys and values

- Start a key with a Latin letter or `_`. Digits are allowed after the first character. Define each key once.
- In `URL="https://example.org/read?id=5"` the second `=` stays in the URL. The editor does not expand variable references.
- Put comments on separate lines, as a trailing `#` and the text after it may become part of the value.

### Saving and validation

Select **Save**.

- The client checks the syntax and points to any line with an error.
- The server checks keys, types, and constraints against the manifest, adds runtime fields, and stores the encrypted environment.
- The editor shows the calculated maximum length of the device file.

:::warning
**Reset** clears the saved values on the instance and reloads the template. Fill in the required fields again and save before installation.
:::

[How the server builds the environment](/development-pepeunit/mechanics/alg-env).

### If validation fails

1. If the server points to a path such as `SENSOR.range[1]`, check the second element of the `range` array on the `SENSOR` line.
2. Compare types and bounds with the selected tag's manifest. For example, `INTERVAL="30"` supplies a string and `INTERVAL=30` supplies a number.
3. Correct the value and save again.

## Installation

In **Installation**, the creator can download the selected [release asset](/developer/release-assets), the complete, validated [`.env`](/developer/files/struct-env-json), and the diagnostic MQTT topic map `io_topics.yml`.

:::warning
The `.env` file contains the Unit token and keys. Keep it where the program expects it and do not share it.
:::

- The guide from `docs.installation` in the selected tag's `unit.yml` appears below when provided.
- For a development tag, run your local build.
- The client library fetches the current MQTT topic map when it connects.

1. Select **Download environment**.
2. If the browser or operating system changed the filename, rename it to `.env` before installation.
3. Use it only on the device it was created for.

To change the settings of a running device, save your edits and send the [environment update command](/user/unit/manage#control-unit).

## First start

Follow the guide in **Installation**. If the selected version provides no guide, open the project README.

- Open **Overview** to see the device state and installed tag.
- Use **Logs** and the [input and output cards](/user/unit/io) for troubleshooting.
- If the device remains offline, check the addresses in `.env` and whether the device can reach HTTP and MQTT from its network.

## Move to another instance

Download the full environment from the new instance and deliver it to the device through the original instance. The first report at the new address confirms the move.

### Preparation

- Prepare the Unit on the new instance manually or through [account transfer](/user/account).
- Check that both instances have the same tag selected and compatible manifests.
- Verify that the device can reach the new address.
- Keep access to the original instance until the move is complete.

### One-time environment delivery

1. On the new instance, open **Installation** for this Unit and download the complete `.env`. Keep the file unchanged. The editor template, blank lines, and comments are invalid for a move.
2. On the original instance, open **Installation** → **Move to another instance** → **Upload .env**. The file is validated on upload.
3. Once validation succeeds, select **Send EnvUpdate**. The Unit receives the uploaded file once, the next time it requests its environment. Until then, you can select **Cancel delivery**.
4. Wait for the Unit's first report on the new instance to confirm the move.

Uploading the file queues it for the device's next request. **Send EnvUpdate** asks the device to make that request.

:::warning
Once the device has received the file, cancelling delivery cannot move it back.
:::

### If the file fails to upload

1. If upload fails, download the complete file again.
2. It must use UTF-8 and include the runtime fields `PU_DOMAIN`, `PU_AUTH_TOKEN` and `PU_TAG_VERSION`.
3. Check the tag and size limit on the original instance.

Keep the file contents private when reporting problems.
