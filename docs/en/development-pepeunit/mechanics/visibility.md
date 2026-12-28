# Unit and UnitIO visibility

## Visibility in 1.7

Once signed in, you can see another Unit's name, icon, Unit and creator IDs, creation time, offline status and last update time. Topics show the name, direction and IDs of the topic, Unit and creator. Search results follow the same rules. The creator and the Unit itself can read Unit state and topic values.

Version 1.7 omits the `visibility_level` setting. See [creator rights and links](/development-pepeunit/mechanics/permission).

## Visibility in 1.6

| Level | Who can see it |
| --- | --- |
| `Public` | All agents allowed to read through the corresponding API endpoint |
| `Internal` | A signed-in `User` or a Unit in this instance |
| `Private` | The creator, the Unit itself, and an agent with [access](/development-pepeunit/mechanics/permission) |

Repositories have a separate [publicity rule](/development-pepeunit/mechanics/entities#repo). Dashboards and notifications are available to their users. An `Admin` or `Owner` role alone does not grant access to someone else's private resources.

## Unit and UnitIO

| Unit | Allowed IO visibility |
| --- | --- |
| `Public` | `Public`, `Internal`, `Private` |
| `Internal` | `Internal`, `Private` |
| `Private` | `Private` |

In 1.6, when tightening a Unit's visibility, the server applies the same level to any IOs that previously had wider visibility. When widening it, adjust IOs individually. Open `Settings` for the Unit or IO to change its level.

## What creators can do

Creators manage their Units and IOs. Unit operations cover the [environment](/developer/files/struct-env-json), [logs](/developer/mqtt/state-mqtt-send#log), [commands](/developer/mqtt/default-mqtt-command), state storage, and firmware. IO operations cover settings, DataPipe collection, clearing samples, and resource usage.

## What agents can do with visible entities

To forward messages between Units, [link an output to an input](/user/unit/io#links). In 1.7 the server checks ownership when a user writes directly via REST. A Unit can write to its own custom input with a `Unit` token when `is_rewritable_input` is enabled.
