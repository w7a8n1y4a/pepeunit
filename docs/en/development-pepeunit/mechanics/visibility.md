# Unit and UnitIO visibility

| Level | Who can see it |
| --- | --- |
| `Public` | All agents allowed to read, including visitors without an account |
| `Internal` | A signed-in `User` or a Unit in this instance |
| `Private` | The creator, the Unit itself, and an agent with [access](/development-pepeunit/mechanics/permission) |

Repositories have a separate [publicity rule](/development-pepeunit/mechanics/entities#repo). Dashboards and notifications are available to their users. An `Admin` or `Owner` role alone does not grant access to someone else's private resources.

## Unit and UnitIO

| Unit | Allowed IO visibility |
| --- | --- |
| `Public` | `Public`, `Internal`, `Private` |
| `Internal` | `Internal`, `Private` |
| `Private` | `Private` |

When tightening a Unit's visibility, the server applies the same level to any IOs that previously had wider visibility. When widening it, adjust IOs individually. Open `Settings` for the Unit or IO to change its level.

## What creators can do

Creators manage their Units, IOs, and grants. Unit operations cover the [environment](/developer/files/struct-env-json), [logs](/developer/mqtt/state-mqtt-send#log), [commands](/developer/mqtt/default-mqtt-command), state storage, and firmware. IO operations cover settings, DataPipe collection, clearing samples, and resource usage.

## What agents can do with visible entities

Agents can open visible Units for inspection. For visible custom IOs, users can check and send input values or [link an output to an input](/user/unit/io#links) if they have compatible types and free slots. A Unit can write through REST to a visible custom input with `is_rewritable_input` enabled. The server checks ownership for system inputs. Editing someone else's Units or IOs and managing their secrets requires creator rights.
