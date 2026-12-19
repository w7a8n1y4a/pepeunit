# Inputs and outputs

A UnitIO is an `Input` or `Output` of a Unit. The server creates them from the `input` and `output` sections of the [manifest](/developer/files/struct-unit-yml) and the standard declarations in the dictionary. Each topic has a type, codec, and QoS.

Open `Units` → the Unit card → `Inputs and outputs` and select a topic.

Section | What it shows or does
-- | --
`Overview` | Latest value, then the topic contract from `unit.yml`. JSON objects and arrays are formatted for reading
`Value` | The full latest value and any message processing error
`Type` | The full YAML message type declaration with fields and constraints
`Send` | Sends a message to an input you have permission to control
`Settings` | Visibility and input write access. Available to the creator
`DataPipe` | [Processing and storage](/user/datapipe/datapipe) for the creator when the instance enables it
`Links` | Outputs linked to an input or inputs linked to an output
`Access` | Grants on a private topic. The creator manages them

The card shows the topic name, direction, and visibility. Use `Refresh` in the header to reload it.

## Commands

Open `Send` to enter a message in the topic's format. When the input has named `examples` in `unit.yml`, selecting one fills the message editor. You can also add a [dashboard control](/user/dashboards) for frequently used messages.

## Value

When MQTT message processing fails, the card marks the failure and the value window shows the details.

### Resources

`GET /api/v1/unit-io/{uuid}/resources` returns average requests and bytes per second and DataPipe storage growth for each hour. ClickHouse keeps up to 90 days of history. For the current window, the server calculates averages over the elapsed part of the hour.

## Settings

- `Visibility` follows the limits of the parent Unit. [Visibility rules](/development-pepeunit/mechanics/visibility#unit-and-unitio).
- `Rewritable` allows other Units with access to send values to the input through REST. Tap `Save` after changing the settings.

## Links

Use `Connect topics` in the Unit's navigation or beside `Inputs and outputs` on a narrow screen. Choose an output and an input, then select `Create link`. When you already have a topic open, choose `Links` → `Connect an output` on an input or `Connect to an input` on an output. The active topic is preselected.

The server checks compatible types, constraints, and units of measurement. If compatibility depends on the value, the client asks for confirmation. Both topics must be visible. [Link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

A link updates the forwarding route on the server. Devices continue subscribing to their own inputs and publishing to their own outputs. To refresh the map after the Unit's topics change, send the standard `io_topics_update` command from a dashboard control.

Open `Links` on either the input or the output to see its linked topics. The link creator or the input creator can remove the link from either side. A link lets a device [find its linked inputs](/development-pepeunit/mechanics/permission#permission-from-link).

## Access

In `Access`, select `Grant access` and choose a user or a unit. To revoke access, open the relevant card under `Granted access` and confirm. [Access grants and their scope](/development-pepeunit/mechanics/permission).
