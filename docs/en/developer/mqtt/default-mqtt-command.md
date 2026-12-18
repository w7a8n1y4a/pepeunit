# Standard Pepeunit MQTT commands

The `v1` dictionary includes the standard input declarations. At startup, the device resolves their addresses from [`io_topics.yml`](/developer/files/struct-io-topics-yml). The server sends JSON objects with a `command` field at QoS 1. The handler accounts for possible repeated delivery.

Request a standard firmware update with the creator’s token through `POST /api/v1/units/{uuid}/firmware/update`. The `latest=true` parameter selects the latest published tag for the unit's branch and release asset. Send the other commands and custom `update` messages through `POST /api/v1/unit-io/{uuid}/messages`. Pass the JSON command as a string in the `state` field. To send a command in the client, select the input on a dashboard control tile.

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
  "pu_tag_version": "v1.6.1",
  "asset_url": "https://pepeunit.example/api/v1/units/12345678-9abc-4def-8123-456789abcdef/firmware/asset?repository_tag_uuid=978afbd1-7164-4860-81ab-51f84dd0611e&asset_name=linux-x86_64.zip",
  "asset_name": "linux-x86_64.zip"
}
```

Download and install the archive or executable from `asset_url`. The `asset_name` field contains the release file name. Report the installed tag in [MQTT state](/developer/mqtt/state-mqtt-send).

## EnvUpdate

`{"command":"EnvUpdate"}` requests the current [`.env`](/developer/files/struct-env-json). When applying it, retain the installed tag until the program is updated. Use the current MQTT settings on the next connection.

## IOTopicsUpdate

`{"command":"IOTopicsUpdate"}` requests [`io_topics.yml`](/developer/files/struct-io-topics-yml). Fetch it, replace changed subscriptions, and update publication addresses. Reuse the current map on reconnect.

## LogSync

When Pepeunit sends `{"command":"LogSync"}`, it clears the DataPipe history of that Unit's `log` output before publishing the MQTT command. The Unit then sends its buffered entries through `log` to repopulate the journal. [Log entry format](/developer/mqtt/state-mqtt-send#log).

## Reset

`{"command":"Reset"}` asks the program to perform its usual restart. The exact action depends on the device and the [library](/developer/libraries/framework).
