# Inputs and outputs

A UnitIO is an `Input` or `Output` of a Unit. The server creates them from the `input` and `output` sections of the [manifest](/developer/files/struct-unit-yml) and the standard declarations in the dictionary. Each topic has a type, codec, and QoS.

Open `Units` → the Unit card → `Inputs and outputs` and select a topic.

Cell | What it shows or does
-- | --
`Topic` | Name, direction, and visibility. Tap to refresh
`Value` | Latest value, message processing error, and topic resources
`Settings` | Visibility, connection limit, and input write access. Available to the creator
`DataPipe` | [Processing and storage](/user/datapipe/datapipe) for the creator when the instance enables it
`Links` | Outputs linked to the input
`Access` | Grants on a private topic. The creator manages them

## Value

To send a message, open `Value` → `Signals` → `New message`. You can also reach the editor from `Units` → `Control` → a unit → an input. The server validates the message against the topic contract when saving a command and when sending it. Enter JSON for `json`, plain text for `utf8`, or Base64 for `raw`. [Message formats](/developer/mqtt/struct-topic-messages).

Saved commands appear under `Units` → `Control`. They stay on the device for the current account and instance. Use `Edit` to change a command or assign a desktop shortcut. Set the shortcut that opens Control under `Account` → `Settings` → `Application` → `Shortcuts`. Closing the desktop window keeps the client running in the background.

When MQTT message processing fails, the card marks the failure and the value window shows the details.

### Resources

Open `Value` → `Resources` to see average requests and bytes per second and DataPipe storage growth for each hour. `GET /pepeunit/api/v1/unit_ios/{uuid}/resources` returns hourly windows from ClickHouse for up to 90 days. For the current window, the server calculates averages over the elapsed part of the hour.

## Settings

- `Max links` sets the number of links for this topic.
- `Visibility` follows the limits of the parent Unit. [Visibility rules](/development-pepeunit/mechanics/visibility#unit-and-unitio).
- `Rewritable` allows other Units with access to send values to the input through REST. Tap `Save` after changing the settings.

## Links

Open `Links` on an input and tap `Add`. Select a Unit and its output. The server checks compatible types, constraints, and units of measurement. If compatibility depends on the value, the client asks for confirmation. Both topics must be visible and have a free link slot. [Link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

A link updates the forwarding route on the server. Devices continue subscribing to their own inputs and publishing to their own outputs. To refresh the map after changes to the Unit's topics, open `Manage unit` → `Signals` → `Update topics`.

The creator of a link or the input creator can remove the link. A link lets a device [find its linked inputs](/development-pepeunit/mechanics/permission#permission-from-link).

## Access

In `Access` → `Add`, select a user or a Unit. Tap an entry to revoke access. [Access grants and their scope](/development-pepeunit/mechanics/permission).
