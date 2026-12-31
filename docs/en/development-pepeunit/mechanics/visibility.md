# Unit and UnitIO visibility

## Visibility in 1.7–1.8

After sign-in you can see summaries of other users’ Units and topics on their cards and in search results.

| Object | Visible details |
| --- | --- |
| Device (`Unit`) | Name, icon, Unit and creator IDs, creation time, offline status and last update time |
| Topic (`UnitIO`) | Name, direction and IDs of the topic, Unit and creator |

The creator and the Unit itself can read Unit state and topic values.

Versions 1.7 and 1.8 omit the `visibility_level` setting. See [creator rights and links](/development-pepeunit/mechanics/permission).

## Visibility in 1.6

| Level | Who can see it |
| --- | --- |
| `Public` | All agents allowed to read through the corresponding API endpoint |
| `Internal` | A signed-in `User` or a Unit in this instance |
| `Private` | The creator, the Unit itself, and an agent with [access](/development-pepeunit/mechanics/permission) |

- Repositories have a separate [publicity rule](/development-pepeunit/mechanics/entities#repo).
- Dashboards and notifications are available to their users.
- An `Admin` or `Owner` role alone does not grant access to someone else's private resources.

## Unit and UnitIO

In version 1.6, the Unit’s visibility limits how widely each topic can be shared.

| Unit | Allowed IO visibility |
| --- | --- |
| `Public` | `Public`, `Internal`, `Private` |
| `Internal` | `Internal`, `Private` |
| `Private` | `Private` |

- In 1.6, when tightening a Unit's visibility, the server applies the same level to any IOs that previously had wider visibility.
- When widening it, adjust IOs individually.

Open `Settings` for the Unit or IO to change its level.

## What creators can do

Creators manage their Units and IOs.

- Unit operations cover the [environment](/developer/files/struct-env-json), [logs](/developer/mqtt/state-mqtt-send#log), [commands](/developer/mqtt/default-mqtt-command), state storage, and firmware.
- IO operations cover settings, DataPipe collection, clearing samples, and resource usage.

## What agents can do with visible entities

To forward messages between Units, [link an output to an input](/user/unit/io#links).

- In 1.7 and 1.8 the server checks ownership when a user writes directly via REST.
- A Unit can write to its own custom input with a `Unit` token when `is_rewritable_input` is enabled.

## Example with two owners

Anna has a sensor with a `temperature` output. Boris wants to use its readings at the input of his controller.

On server 1.8, Boris can find the sensor and its IO direction. Search results do not expose measurement history, sensor secrets, or permission to send commands to the sensor.

| Where the Units are | Who proposes | Who approves |
| --- | --- | --- |
| On one instance | Anna selects her output and the input on Boris’s controller | Boris |
| On different instances with mutual trust | Anna can send the same proposal. Boris can also start from his input, find Anna’s sensor through federation and select `temperature` | The other Unit’s owner on their instance |

If Boris signs first, he only needs a session on the controller’s instance to send the proposal. Anna reviews and signs it on the sensor’s instance. In either case, new readings flow from Anna’s sensor to the input on Boris’s controller.

Each owner keeps access to their own Unit's history. Either side can stop delivery from [Links](/user/links).
