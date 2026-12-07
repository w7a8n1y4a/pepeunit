# Pepeunit entities

## Main entities

| Entity | Purpose |
| --- | --- |
| `User` | Account with a public key, [role](/development-pepeunit/mechanics/roles), and status |
| `Repo` | Git repository with synchronized tags, release assets, branches, and `unit.yml` metadata |
| `Unit` | Device or program created from a `Repo`, with a creator, target version, environment, and token |
| `UnitIO` | Typed input or output from the manifest or standard topic dictionary |
| `Link` | Message route from an `Output` to an `Input` within an instance |
| `Permission` | Creator-granted [access](/development-pepeunit/mechanics/permission) to a Unit or IO |
| `Dashboard`, `DashboardPanel` | A Grafana dashboard and an individual visualization with IO assignments |
| `Peer` | A neighboring instance known to the server |
| `Notification`, `NotificationSettings` | Notifications and delivery preferences for one user |
| `OperationTask` | Background operation record, whose result arrives as a notification |
| `InstanceSettings` | Instance settings managed by the `Owner` |
| `Icon` | PNG image for a user, repository, Unit, dashboard, or instance |

## How entities relate

Each Unit uses one Repo and has its own creator. Its IOs are created from [`unit.yml`](/developer/files/struct-unit-yml), including standard dictionary declarations. Unit visibility bounds IO visibility. Links and permissions are deleted with the entities they reference. Remove linked Units before deleting a Repo.

PostgreSQL stores DataPipe configurations and `LastValue` samples. ClickHouse stores DataPipe history, including Unit log batches, and resource measurements.

## Repo

Public repositories are listed without authentication. Private repositories are listed for registered users. Syncing or creating a Unit requires valid hosting credentials. Credentials are stored [encrypted](/development-pepeunit/mechanics/cipher) per user. Credential states are `Valid`, `NotVerified`, and `Error`. Sync states are `Processing`, `Updated`, and `Error`. [Working with repositories](/user/repo).

## UnitIO

| Field | Purpose |
| --- | --- |
| `type`, `topic_name` | Direction and manifest name |
| `visibility_level` | [Visibility](/development-pepeunit/mechanics/visibility) |
| `is_rewritable_input` | Allows another Unit to send a value to the input if it has access |
| `max_connections` | Maximum links for the IO |
| `last_message_error` | Latest MQTT processing error |
| `is_data_pipe_active` | Enables sample collection by the [pipeline](/user/datapipe/datapipe) |

## Peer

`Trust` permits polling, `Pending` awaits an administrator's decision, and `Blocking` disables the exchange. [Federation](/development-pepeunit/mechanics/federation).

## Agents and entities

Authorization uses the agent type from the token and checks the role for a `User`. [Agent types](/development-pepeunit/mechanics/roles#agents).
