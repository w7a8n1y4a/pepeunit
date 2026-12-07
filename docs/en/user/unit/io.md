# Inputs and outputs

A UnitIO is an `Input` or `Output` of a Unit. The server creates them from the `input` and `output` sections of the [manifest](/developer/files/struct-unit-yml) and the standard declarations in the dictionary. Each topic has a type, codec, and QoS.

Open `Units` → the Unit card → `Inputs and outputs` and select a topic.

Cell | What it shows or does
-- | --
`Topic` | Name, direction, and visibility. Tap to refresh
`Value` | Latest value, message processing error, and topic resources
`Signals` | Send messages and manage saved commands for an input
`Settings` | Visibility and input write access. Available to the creator
`DataPipe` | [Processing and storage](/user/datapipe/datapipe) for the creator when the instance enables it
`Links` | Outputs linked to the input
`Access` | Grants on a private topic. The creator manages them

## Signals

Open an input and select `Signals` → `New signal`. Enter a name and a message. The server validates the input contract when you save or send a signal. Use JSON for `json`, plain text for `utf8`, or Base64 for `raw`. [Message formats](/developer/mqtt/struct-topic-messages).

The server stores commands for each account and input. Tap a signal to send it. Choose `Edit` first to change a name or message.

The `env_update`, `io_topics_update`, `log_sync`, and `reset` inputs have fixed signals. The `update` input includes an update to the latest published tag for the configured branch and release asset. You can add custom signals that follow the input contract.

On desktop, enter a local shortcut in the signal editor. Set the shortcut that opens `Units` under `Account` → `Settings` → `Application` → `Shortcuts`. Closing the window keeps the desktop client running in the background.

## Value

When MQTT message processing fails, the card marks the failure and the value window shows the details.

### Resources

Open `Value` → `Resources` to see average requests and bytes per second and DataPipe storage growth for each hour. `GET /pepeunit/api/v1/unit_ios/{uuid}/resources` returns hourly windows from ClickHouse for up to 90 days. For the current window, the server calculates averages over the elapsed part of the hour.

## Settings

- `Visibility` follows the limits of the parent Unit. [Visibility rules](/development-pepeunit/mechanics/visibility#unit-and-unitio).
- `Rewritable` allows other Units with access to send values to the input through REST. Tap `Save` after changing the settings.

## Links

Open `Links` on an input and tap `Add`. Select a Unit and its output. The server checks compatible types, constraints, and units of measurement. If compatibility depends on the value, the client asks for confirmation. Both topics must be visible. [Link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

A link updates the forwarding route on the server. Devices continue subscribing to their own inputs and publishing to their own outputs. To refresh the map after the Unit's topics change, open the `io_topics_update` input and send its standard signal.

The creator of a link or the input creator can remove the link. A link lets a device [find its linked inputs](/development-pepeunit/mechanics/permission#permission-from-link).

## Access

In `Access` → `Add`, select a user or a Unit. Tap an entry to revoke access. [Access grants and their scope](/development-pepeunit/mechanics/permission).
