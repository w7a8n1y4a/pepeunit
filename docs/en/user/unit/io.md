# Inputs and outputs

A UnitIO is an `Input` or `Output` of a Unit. The server creates them from the `input` and `output` sections of the [manifest](/developer/files/struct-unit-yml) and the standard declarations in the dictionary. Each topic has a type, codec, and QoS.

Open `Units` → the Unit card → `Inputs and outputs` and select a topic.

Cell | What it shows or does
-- | --
`Topic` | Name, direction, and visibility. Tap to refresh
`Overview` | Previews of the topic declaration in `unit.yml` and the latest value, with JSON object and array formatting
`Value` | The full latest value and any message processing error
`Type` | The full YAML message type declaration with fields and constraints
`Settings` | Visibility and input write access. Available to the creator
`DataPipe` | [Processing and storage](/user/datapipe/datapipe) for the creator when the instance enables it
`Links` | Outputs linked to the input
`Access` | Grants on a private topic. The creator manages them

## Commands

Add a control tile to a dashboard and select the input, then enter a message or choose a command from the topic schema. [Dashboard controls](/user/dashboards).

## Value

When MQTT message processing fails, the card marks the failure and the value window shows the details.

### Resources

`GET /api/v1/unit-io/{uuid}/resources` returns average requests and bytes per second and DataPipe storage growth for each hour. ClickHouse keeps up to 90 days of history. For the current window, the server calculates averages over the elapsed part of the hour.

## Settings

- `Visibility` follows the limits of the parent Unit. [Visibility rules](/development-pepeunit/mechanics/visibility#unit-and-unitio).
- `Rewritable` allows other Units with access to send values to the input through REST. Tap `Save` after changing the settings.

## Links

Open `Links` on an input and tap `Add`. Select a Unit and its output. The server checks compatible types, constraints, and units of measurement. If compatibility depends on the value, the client asks for confirmation. Both topics must be visible. [Link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

A link updates the forwarding route on the server. Devices continue subscribing to their own inputs and publishing to their own outputs. To refresh the map after the Unit's topics change, send the standard `io_topics_update` command from a dashboard control.

Open `Links` on either the input or the output to see its linked topics. The link creator or the input creator can remove the link from either side. A link lets a device [find its linked inputs](/development-pepeunit/mechanics/permission#permission-from-link).

## Access

In `Access`, select `Grant access` and choose a user or a unit. To revoke access, open the relevant card under `Granted access` and confirm. [Access grants and their scope](/development-pepeunit/mechanics/permission).
