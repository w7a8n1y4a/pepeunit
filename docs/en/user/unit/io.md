# Inputs and outputs

A UnitIO is an `Input` or `Output` of a Unit.

The server creates them from the `input` and `output` sections of the [manifest](/developer/files/struct-unit-yml) and the standard declarations in the dictionary. Each topic has a type, codec, and QoS.

Open `Units` → the Unit card → `Inputs and outputs` and select a topic. In versions 1.7 and 1.8 you can only see a [summary](/development-pepeunit/mechanics/visibility) for another user's topics.

| Section | What it shows or does |
| --- | --- |
| `Overview` | Latest value, then the topic contract from `unit.yml`. JSON objects and arrays are formatted for reading |
| `Value` | The full latest value and any message processing error |
| `Type` | The full YAML message type declaration with fields and constraints |
| `Send` | Sends a message to an input you have permission to control |
| `Settings` | Visibility (1.6) and input write access. Available to the creator |
| `DataPipe` | [Processing and storage](/user/datapipe/datapipe) for the creator when the instance enables it |
| `Links` | On 1.6 instances, lists [linked topics](/user/unit/io#links) |
| `Access` (1.6) | Grants on a private topic. The creator manages them |

The card shows the topic name and direction. In 1.6 it also shows visibility. Use `Refresh` in the header to reload it.

If sending a command returns `BILLING_PAUSED` (code `495126`), check the topic creator’s [available funds and daily limit](/user/account#if-unitio-processing-pauses). Instance calibration also pauses processing.

## Commands

Open `Send` to enter a message in the topic's format. When the input has named `examples` in `unit.yml`, selecting one fills the message editor.

You can also add a [dashboard control](/user/dashboards) for frequently used messages.

1. Under **Type**, check the codec, required fields, limits and units of measurement. Use each example below only with an input that matches it.
2. Select **Load an example** if one is available. Review or edit the value before sending it.
3. Select **Send**. The “Message sent” response confirms submission. Check the device state or feedback output to verify the result.

| Format | Example |
| --- | --- |
| JSON | `{"enabled":true,"level":3}` for an object with two fields. Use quotes for a string, for example `"start"` |
| Text | `start` without quotes if the device expects exactly five characters |
| Bytes | Under **Byte format** choose HEX or Base64. `00 FF` in HEX and `AP8=` in Base64 represent the same two bytes |

## Value

When MQTT message processing fails, the card marks the failure and the value window shows the details.

Compare the received value with the type in `unit.yml`. Common problems include a string in place of a number, a missing required field or a value outside the permitted range.

If a latest value is visible but the history has no record, check the saved policy, filters and time range in [DataPipe](/user/datapipe/datapipe).

### Resources

`GET /api/v1/unit-io/{uuid}/resources` returns average requests and bytes per second and DataPipe storage growth for each hour.

- ClickHouse keeps up to 90 days of history.
- For the current window, the server calculates averages over the elapsed part of the hour.

The [storage calculation](/development-pepeunit/mechanics/billing) uses the total size of saved values at hour end. Even if storage growth is zero, previously saved data still occupies space.

## Settings

- In 1.6, `Visibility` follows the limits of the parent Unit. [Visibility rules](/development-pepeunit/mechanics/visibility#unit-and-unitio).
- In 1.7 and 1.8, **Allow overwriting the input** lets the Unit itself send values to its own custom input over REST. The change is saved immediately.

To forward messages between devices, [create a link](/user/links).

## Links

Sign in and open **Links** from the main menu. Select **Create link**, then choose the output that sends messages and the input that receives them.

### On one instance

On one instance, start from your own output. If another user owns the input, they need to accept your proposal.

- Search by device name in each column, then select a device to search its topics.
- Switch **Mine** to **All** to find another user's input.

### Across instances

You only need a session on your Unit’s instance to propose a link.

1. For a link between instances, select **External**.
2. Under **On another instance**, choose **Input** to send data from your output or **Output** to receive data at your input.
3. Select your topic on the current instance. On the other side, find a trusted instance by address, name or fingerprint. Instances without a public address are reachable through a gateway.
4. Choose the remote Unit and topic. They can belong to another user.

### Approval and compatibility

- The proposer reviews the contract and signs the proposal. Linking two of your own Units on one instance requires no signatures.
- The other Unit’s owner accepts on their instance under **Links → Filters → Proposals**. If you own both Units on different instances, sign the contract on each instance.

The server checks types, constraints and units of measurement for compatibility. When linking your own topics directly on one instance, the client asks for confirmation if compatibility depends on the value.

Both topics must be visible. [Link compatibility](/developer/mqtt/struct-topic-messages#link-compatibility).

A link updates the forwarding route on the server. Devices continue subscribing to their own inputs and publishing to their own outputs.

To refresh the map after the Unit's topics change, send the standard `io_topics_update` command from a dashboard control.

### Finding an existing link

- On instances running 1.7 or 1.8, open **Links** from the main menu to see existing links.
- On 1.6 instances, open **Links** on the input or output card. There the link creator or the input creator can remove the link from either side.

## Access

In 1.7 and 1.8, a [link](/development-pepeunit/mechanics/permission#what-a-link-allows) allows messages to pass between topics. The creator retains control over the settings.

- On 1.6 instances, in `Access`, select `Grant access` and choose a user or a unit.
- To revoke access, open the relevant card under `Granted access` and confirm.

[Access grants and their scope](/development-pepeunit/mechanics/permission).
