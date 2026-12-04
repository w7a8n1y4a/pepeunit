# Standard Pepeunit MQTT commands

The `v1` dictionary includes the standard input declarations. At startup, the device resolves their addresses from [`io_topics.yml`](/developer/files/struct-io-topics-yml). The server sends JSON objects with a `command` field at QoS 1. The handler accounts for possible repeated delivery.

Automation can invoke a command through `POST /pepeunit/api/v1/units/send_command_to_input_base_topic/{uuid}?command=Update` with the creator's token. In the client, the same operations are under `Control unit` → `Commands`.

Command | Input name | Device action
-- | -- | --
`Update` | `update` | Download and apply the selected version
`EnvUpdate` | `env_update` | Read `.env` again
`IOTopicsUpdate` | `io_topics_update` | Replace the address map and subscriptions
`LogSync` | `log_sync` | Publish the local log through the `log` output
`Reset` | `reset` | Restart the device or program

## Update

```json
{"command":"Update","pu_commit_version":"0123456789abcdef0123456789abcdef01234567"}
```

For compiled Units, the command also includes a `compiled_firmware_link` from the release for the selected platform. An interpreted Unit downloads the [archive](/developer/files/struct-archive-update). After installation, report the actual SHA in the [state](/developer/mqtt/state-mqtt-send). The command status depends on confirmation from the device. [Version selection and updates](/development-pepeunit/mechanics/update-system).

## EnvUpdate

`{"command":"EnvUpdate"}` requests the current [`.env`](/developer/files/struct-env-json). When applying it, retain the installed SHA until the program is updated. Use the current MQTT settings on the next connection.

## IOTopicsUpdate

`{"command":"IOTopicsUpdate"}` requests [`io_topics.yml`](/developer/files/struct-io-topics-yml). Fetch it, replace changed subscriptions, and update publication addresses. Reuse the current map on reconnect.

## LogSync

`{"command":"LogSync"}` requests a batch of local entries on `log`. The server clears the Unit's previous log when sending the command. [Log entry format](/developer/mqtt/state-mqtt-send#log).

## Reset

`{"command":"Reset"}` asks the program to perform its usual restart. The exact action depends on the device and the [library](/developer/libraries/framework).
