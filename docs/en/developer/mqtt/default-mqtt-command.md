# Standard Pepeunit MQTT commands

The `v1` dictionary includes the standard input declarations. At startup, the device resolves their addresses from [`io_topics.yml`](/developer/files/struct-io-topics-yml).

The server sends JSON objects with a `command` field at QoS 1. The handler accounts for possible repeated delivery.

## Sending a command

Open **Commands** on the Unit page. For API calls, send the creator's JWT in `x-auth-token`. The two requests use different UUIDs.

- `POST /api/v1/units/{uuid}/firmware/update` takes the **Unit UUID**.
  - The default uses the selected version.
  - Add `?latest=true` to select the most recent [published release](/developer/release-assets) matching the Unit's branch and asset name.
- `POST /api/v1/unit-io/{uuid}/messages` takes the **input UUID**.
  - The `state` value is a string containing the command JSON.

For the `env_update` input, use this request body.

```json
{"state":"{\"command\":\"EnvUpdate\"}"}
```

The device receives only `{"command":"EnvUpdate"}` over MQTT. The `state` field belongs to the HTTP request. Use `firmware/update` for standard updates so the instance builds the URL and tracks installation.

Command | Input name | Device action
-- | -- | --
`Update` | `update` | Download and apply the selected version
`EnvUpdate` | `env_update` | Read `.env` again
`IOTopicsUpdate` | `io_topics_update` | Replace the address map and subscriptions
`LogSync` | `log_sync` | Publish the local log through the `log` output
`Reset` | `reset` | Restart the device or program

## Update

```json
{
  "command": "Update",
  "pu_tag_version": "v2.0.0",
  "asset_url": "https://pepeunit.example/api/v1/units/12345678-9abc-4def-8123-456789abcdef/firmware/asset?repository_tag_uuid=978afbd1-7164-4860-81ab-51f84dd0611e&asset_name=linux-x86_64.zip",
  "asset_name": "linux-x86_64.zip"
}
```

- `pu_tag_version` is the Unit program tag, here `v2.0.0`.
- `asset_name` is the release file name.
- `asset_url` is the full URL of the archive or executable.

**Request outcome**

- A 204 response from `firmware/update` indicates that the command was sent.
- On a 409 conflict, read the current selection again before retrying.

**Device steps**

1. Download the archive or executable from `asset_url`. Send credentials only to the Unit's own instance and strip them on cross-origin redirects.
2. Compare the command tag with the environment downloaded separately.
3. Install the program. Keep the previous version if the download fails. A repeated command must not start a parallel installation.
4. After startup, send the new tag in [MQTT state](/developer/mqtt/state-mqtt-send).

Wait for a report from the running Unit with the new tag.

## EnvUpdate

`{"command":"EnvUpdate"}` requests the current [`.env`](/developer/files/struct-env-json).

1. When applying it, retain the installed tag until the program is updated.
2. Use the current MQTT settings on the next connection.

3. If the broker address or token changed, rebuild the connection and wait for the subscriptions.
4. In 1.8 the Unit may receive a one-time file pointing to a new instance. Request a fresh topic map there.
5. On failure retain the working configuration and report the error without logging the file.

## IOTopicsUpdate

`{"command":"IOTopicsUpdate"}` requests [`io_topics.yml`](/developer/files/struct-io-topics-yml).

1. Fetch it, replace changed subscriptions, and update publication addresses.
2. Reuse the current map on reconnect.

## LogSync

1. When Pepeunit sends `{"command":"LogSync"}`, it clears the DataPipe history of that Unit's `log` output before publishing the MQTT command.
2. The Unit then sends its buffered entries through `log` to repopulate the journal.

[Log entry format](/developer/mqtt/state-mqtt-send#log).

:::warning Keep a copy of important logs
Save any entries you need from the instance before syncing. The device cannot restore records already evicted from its local buffer.
:::

## Reset

`{"command":"Reset"}` asks the program to perform its usual restart. The exact action depends on the device and the [library](/developer/libraries/framework).
