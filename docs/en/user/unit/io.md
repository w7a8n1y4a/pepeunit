# Inputs and outputs

A UnitIO is an `Input` or `Output` of a Unit. The server creates them from the `input` and `output` sections of the [manifest](/developer/files/struct-unit-yml) and the standard declarations in the dictionary. Each topic has a type, codec, and QoS.

Open `Units` → the Unit card → `Inputs and outputs` and select a topic. In version 1.7 you can only see a [summary](/development-pepeunit/mechanics/visibility) for another user's topics.

Section | What it shows or does
-- | --
`Overview` | Latest value, then the topic contract from `unit.yml`. JSON objects and arrays are formatted for reading
`Value` | The full latest value and any message processing error
`Type` | The full YAML message type declaration with fields and constraints
`Send` | Sends a message to an input you have permission to control
`Settings` | Visibility (1.6) and input write access. Available to the creator
`DataPipe` | [Processing and storage](/user/datapipe/datapipe) for the creator when the instance enables it
`Links` | On 1.6 instances, lists [linked topics](/user/unit/io#links)
`Access` (1.6) | Grants on a private topic. The creator manages them

The card shows the topic name and direction. In 1.6 it also shows visibility. Use `Refresh` in the header to reload it.

## Commands

Open `Send` to enter a message in the topic's format. When the input has named `examples` in `unit.yml`, selecting one fills the message editor. You can also add a [dashboard control](/user/dashboards) for frequently used messages.

## Value

When MQTT message processing fails, the card marks the failure and the value window shows the details.

### Resources

`GET /api/v1/unit-io/{uuid}/resources` returns average requests and bytes per second and DataPipe storage growth for each hour. ClickHouse keeps up to 90 days of history. For the current window, the server calculates averages over the elapsed part of the hour.

## Settings

- In 1.6, `Visibility` follows the limits of the parent Unit. [Visibility rules](/development-pepeunit/mechanics/visibility#unit-and-unitio).
- In 1.7, `Rewritable` lets the Unit send values to its own custom input over REST. Tap `Save` after making changes.

## Links

Sign in and open **Links** from the main menu. Select **Create link**, then choose the output that sends messages and the input that receives them.

By default, both devices are on the current instance. Search by device name in each column, then select a device to search its topics. Switch **Mine** to **All** to find another user's input.

For a link between instances, select **External**. Choose **Input** or **Output** for the remote end. Find a trusted instance by address, name or fingerprint. To use a remote output, sign in on that instance first. Choose your own output and your input on the current instance.

For an external link or another user's input, review the contract and sign the proposal. The input owner accepts it under **Links → Proposals**. This second signature is required even if you own both devices on different instances.

The server checks compatible types, constraints, and units of measurement. If compatibility depends on the value, the client asks for confirmation. Both topics must be visible. [Link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

A link updates the forwarding route on the server. Devices continue subscribing to their own inputs and publishing to their own outputs. To refresh the map after the Unit's topics change, send the standard `io_topics_update` command from a dashboard control.

On 1.7 instances, open **Links** from the main menu to see existing links. On 1.6 instances, open **Links** on the input or output card. There the link creator or the input creator can remove the link from either side.

## Access

In 1.7, a [link](/development-pepeunit/mechanics/permission#what-a-link-allows) allows messages to pass between topics. The creator retains control over the settings.

On 1.6 instances, in `Access`, select `Grant access` and choose a user or a unit. To revoke access, open the relevant card under `Granted access` and confirm. [Access grants and their scope](/development-pepeunit/mechanics/permission).
