# Pepeunit entities

## Main entities

| Entity | Purpose |
| --- | --- |
| `User` | Account with a public key, [role](/development-pepeunit/mechanics/roles), and status |
| `Repo` | Git repository with synchronized tags, release assets, branches, and `unit.yml` metadata |
| `Unit` | Device or program created from a `Repo`, with a creator, target version, environment, and token |
| `UnitIO` | Typed input or output from the manifest or standard topic dictionary |
| `Link` | Message route from an `Output` to an `Input` within or between instances |
| `Permission` (1.6) | Creator-granted [access](/development-pepeunit/mechanics/permission) to a Unit or IO |
| `Dashboard`, `DashboardPanel` | A Pepeunit dashboard and a visualization tile with IO assignments |
| `Peer` | A neighboring instance known to the server |
| `Notification`, `NotificationSettings` | Notifications and delivery preferences for one user |
| `OperationTask` | Background operation record, whose result arrives as a notification |
| `InstanceSettings` | Instance settings managed by the `Owner` |
| `Icon` | PNG image for a user, repository, Unit, or instance |

## How entities relate

- Each Unit uses one Repo and has its own creator.
- Its IOs are created from [`unit.yml`](/developer/files/struct-unit-yml), including standard dictionary declarations.
- The creator manages their own Units and IOs under the [access rules](/development-pepeunit/mechanics/permission).
- Remove linked Units before deleting a Repo.

PostgreSQL stores DataPipe configurations and `LastValue` samples. ClickHouse stores DataPipe history, including Unit log batches, and resource measurements.

## Repo

After signing in, you can see both public and private repositories in the list.

- Syncing a private repository or creating a Unit from it requires valid hosting credentials.
- Credentials are stored [encrypted](/development-pepeunit/mechanics/cipher) per user.

| Check | Possible states |
| --- | --- |
| Git hosting credentials | `Valid`, `NotVerified`, `Error` |
| Repository sync | `Processing`, `Updated`, `Error` |

[Working with repositories](/user/repo).

## UnitIO

| Field | Purpose |
| --- | --- |
| `type`, `topic_name` | Direction and manifest name |
| `visibility_level` (1.6) | [Visibility](/development-pepeunit/mechanics/visibility) |
| `is_rewritable_input` | In 1.7 allows the Unit to write to its own custom input over REST |
| `last_message_error` | Latest MQTT processing error |
| `is_data_pipe_active` | Enables sample collection by the [pipeline](/user/datapipe/datapipe) |

## Peer

In 1.7 a new peer starts as `New`. At `Pending`, the owner verifies the key fingerprint. `Trust` allows data exchange and `Blocked` blocks the peer. See [federation](/development-pepeunit/mechanics/federation).

## Agents and entities

Authorization uses the agent type from the token and checks the role for a `User`. [Agent types](/development-pepeunit/mechanics/roles#agents).

## Identifier scope

| Value | How to use it |
| --- | --- |
| `User.uuid` and key fingerprint | The UUID addresses an account on one instance. The fingerprint identifies the same public key on another instance |
| `Repo` and tag | A tag row UUID belongs to one database. [Account transfer](/user/account) matches the repository, tag name, and release filename |
| `UnitIO.uuid` | Identifies one input or output. A tile on another Unit may use the same topic name |
| `Peer.uuid` and `instance_key_hash` | Use the local peer UUID for REST requests to your server. Use the fingerprint to verify server identity |
| `proposal_uuid` | Connects both sides of one signed proposal. Its lifecycle uses `Pending`, `Active`, and `Deleted` |

For an external link, each instance stores its own local endpoint. The contract identifies each endpoint by instance and owner fingerprints, Unit UUID and IO UUID.

- `direction` in a signed link record identifies the current owner’s side, `Input` or `Output`.
- `"initiator":"Input"` in `payload` means the input owner signed first. An omitted `initiator` means the output owner signed first.
- Messages always flow from `Output` to `Input`.

A `Deleted` link is hidden. Redelivery of an old proposal must not activate it again.
