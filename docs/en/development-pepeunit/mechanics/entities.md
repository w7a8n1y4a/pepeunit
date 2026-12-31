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
| `is_rewritable_input` | In 1.8 allows the Unit to write to its own custom input over REST |
| `last_message_error` | Latest MQTT processing error |
| `is_data_pipe_active` | Enables sample collection by the [pipeline](/user/datapipe/datapipe) |

## Usage and charges

Records belong to a user UUID on one instance. The same public key on two instances has two independent accounts. The [cost calculation](/development-pepeunit/mechanics/billing) uses data from two stores.

| Storage | Purpose |
| --- | --- |
| ClickHouse · `unit_io_resources_aggregation` and `unit_io_storage_hours` | Message counters and hourly storage snapshots per UnitIO |
| ClickHouse · `instance_resources_samples` | Load samples used to compute the multiplier and estimate costs |
| PostgreSQL · `billing_schedule`, `billing_rate_hours` | Next billable hour, daily top-up date, rate parameters and minute multipliers |
| PostgreSQL · `billing_user_hours` | Usage, cost before caps, effective daily limit and debits from each balance |
| PostgreSQL · `users` | Current wallet binding, bonus balance, spending cap and permission to use the main balance |
| PostgreSQL · `billing_eth_cursors`, `billing_eth_deposits`, `billing_eth_wallet_history` | Scan position, finalized transfers and the periods when previous addresses were active |

The main balance is the sum of deposits credited to this user minus all main-balance debits. Changing a wallet preserves the history. See [how the server credits ETH](/development-pepeunit/mechanics/api#how-the-server-credits-eth).

## Peer

In 1.8 a new peer starts as `New`. At `Pending`, the owner verifies the key fingerprint. `Trust` allows data exchange and `Blocked` blocks the peer. See [federation](/development-pepeunit/mechanics/federation).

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
