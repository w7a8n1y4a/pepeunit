# Instance federation

Federation links UnitIO across instances and brings public repositories into a shared catalog. A user can move their account and switch running Units to another instance.

Today, instances exchange public profiles, addresses, and repositories. UnitIO delivery works within a single instance. [Current federation](/development-pepeunit/mechanics/federation)

Keep the `unit.yml` contract and existing local links. The `peers`, catalog, and inter-server protocol formats can change. The new protocol has an explicit version.

## Instance key

The `Owner` creates the instance private key. The backend receives it through a read-only volume and derives the ML‑DSA‑87 public key. Every instance backup includes the private key. Restoring an instance reuses the same key.

The `instance_key_hash` is the SHA‑256 digest of the public key bytes in lowercase hex. It is the primary identifier for `Global` and `Local` instances in peer lookup, links, and routing. The domain provides a connection address and can change while links remain in place. Replacing the key creates a new identifier. A `Global` instance publishes the hash and public key at `GET /api/v1/instance`.

## Instances and trust

- A `Global` instance accepts gRPC connections at a public address. A `Local` instance initiates a bidirectional stream to one or more `Global` gateways listed in its signed connection data. A route selects one gateway for each `Local` endpoint.
- Only the `Owner` manages peers. The gateway `Owner` approves a `Local` connection. With the `Local` instance's permission, the gateway publishes its signed connection data and the gateway's signed confirmation that it accepts that `Local` instance. Other instances use these records to find its available gateways.
- The backend signs connection data with the instance key. An address or gateway list change requires a new revision. Synchronization accepts newer, unexpired, signed records. On gRPC session startup, both peers prove possession of their keys by signing one-time challenges.
- The backend recomputes `instance_key_hash` and verifies the connection data signature. For a known peer, it compares the full public key with the stored key. If a different key is presented for the same hash, the backend rejects the request and preserves the record and its trust status.

| `peers` status | Rule |
| --- | --- |
| `Pending` | The peer is awaiting approval or suspended. The peer key and reachability can be checked. |
| `Trust` | The `Owner` approved exchange after checking the fingerprint through a trusted channel. The backend uses the stored key for subsequent connections. |
| `Blocked` | The `Owner` blocked exchange and selected a reason. |

**Changes to `peers`**

| Field | Change |
| --- | --- |
| `uuid` | Local primary key. |
| `instance_key_hash` | Required unique key fingerprint. |
| `public_key` | Required full ML‑DSA‑87 public key. |
| `peer_type` | `Global` or `Local`. |
| `url` | Base HTTP(S) address entered when adding the peer in the app or on the server. It contains the scheme, ASCII hostname, and an optional port. The backend appends `/api/v1/instance` when fetching the profile. Peers can share an address. A database constraint requires `url` for `Global` and allows it to be absent for `Local`. |
| `state` | The fetched instance profile. |
| `relay_instance_key_hashes` | List of `Global` gateway key hashes from the signed connection data, stored as JSONB. The database requires a nonempty list for `Local`. |
| `trust_status` | Existing field. Rename `Blocking` to `Blocked`. |
| `block_reason` | Typed reason. The database requires it for `Blocked` and requires an empty field for other statuses. |

When blocking a peer, the `Owner` selects `ExcessiveLoad`, `AbnormalTraffic`, `SuspectedFraud`, or `Other` on its card.

## Unit visibility changes

- Remove `visibility_level` and `Permission` for Unit and UnitIO. The catalog of Units and their regular IOs is open without signing in. Federated search shows the same basic cards.
- A Unit card shows the UUID, name, image, public repository name, and online status. An IO card shows the UUID, name, and type. An `Input` accepts values and an `Output` sends them.
- Among users, only the `Creator` has direct access to IO values, schemas, MQTT topics, full state, firmware version, ENV, storage, and DataPipe. The `Creator` changes settings, including `is_rewritable_input`.

## Links section

The top-level menu includes Federation (formerly Network), Repositories, Units, and Links.

Links brings local and cross-instance links together. The form lets the user select the sending `Output` and receiving `Input` by UUID, with separate instance and IO search for each endpoint. On wide screens, the output selector is on the left and the input selector is on the right. A cross-instance request appears in the input owner's notifications. An active `Link` delivers values from the specified output to the specified input.

## UnitIO link between instances

1. Participants sign in on their respective instances. Before the contract is signed, the instances exchange signed attestations of the owner and their public key for the selected `Output` and `Input`. The flow is the same for one account on both instances and for two different accounts.
2. The contract records the `proposal_uuid`, revision number, instance and owner key hashes, both UnitIO UUIDs, the `Output → Input` direction, schema version, and delivery rules. The output owner signs the contract with their private key in the client.
3. The input instance checks the signature and compatibility against `unit.yml` before sending a notification. A definite incompatibility returns `UnitYamlIncompatible` to the initiator automatically without exposing the private schema. If compatible, the input owner rejects the request with a typed reason or signs the same bytes with their key.
4. The input instance stores the contract with both signatures and enables receipt. The output instance verifies the response, stores the same contract, and enables sending. Repeating a decision for the same revision returns the recorded result. Decisions for outdated revisions are rejected.
5. A contract change requires the next revision number and two new signatures. Either owner can sign a revocation. Revocation disables the link and closes that revision for delivery.

**Changes to `links`**

| Field | Change |
| --- | --- |
| `uuid`, `creator_uuid` | Local record UUID and local creator. |
| `link_type` | `Internal` or `External`. |
| `output_uuid`, `input_uuid` | `Internal` has both FKs to `units_io`. `External` has the FK for its local endpoint only. The signed external contract contains both UUIDs. |
| `remote_peer_uuid` | Required FK to `peers.uuid` of the other endpoint instance for `External`. The output side records the input instance and the input side records the output instance. |
| `proposal_uuid`, `revision` | Shared proposal UUID and monotonically increasing revision number. The pair of `remote_peer_uuid` and `proposal_uuid` is unique. |
| `signed_contract_hash` | Shared fingerprint of the signed revision. It becomes available once both signatures exist and is the SHA‑256 digest of a canonical representation of the exact contract bytes and both signatures in a fixed order. The pair of `remote_peer_uuid` and `signed_contract_hash` is unique when the hash is set. |
| `status`, `rejection_reason` | External link state `Pending`, `Active`, `Rejected`, or `Revoked`. `Rejected` requires a typed reason, such as `UnitYamlIncompatible` or `DeclinedByOwner`. |
| `contract_bytes` | Exact contract bytes signed by both participants. |
| `output_public_key`, `input_public_key` | Full verified owner public keys for signature verification on both instances. |
| `output_signature`, `input_signature` | Separate signatures by the output and input owners over `contract_bytes`. |

The local router loads `Internal` links with two local endpoints. The external router loads active `External` links. If reachability or `Trust` is lost, the contract is retained and delivery pauses.

## Transport and routing

The first protocol version supports five route shapes in both directions.

| Route | Delivery |
| --- | --- |
| `Global ↔ Global` | Direct bidirectional gRPC channel between the instances. |
| `Local ↔ Global` | The `Global` endpoint is the `Local` instance's own gateway. |
| `Local ↔ Global ↔ Global` | The `Local` instance's gateway connects directly to the `Global` endpoint. |
| `Local ↔ Global ↔ Local` | The shared gateway forwards the packet to the receiving `Local` instance's stream. |
| `Local ↔ Global ↔ Global ↔ Local` | The two `Local` gateways connect directly. The receiving gateway forwards the packet to the recipient's stream. |

- When a Unit publishes a value to an output MQTT topic, the backend finds the active external links and builds a route to each final peer from `peers` and signed gateway records. For two `Local` instances, it looks for a shared gateway first. Otherwise, it selects one gateway at each end and a direct hop between them. The signed packet carries the route as a sequence of distinct instance key hashes. Routing through a third `Global` or around a blocked hop is prohibited.
- A channel serves all links between a pair of adjacent instances. The backend opens it on demand for the first send and reuses it for later messages. The channel cache lives in process memory. The idle timeout adapts to traffic frequency. The channel stays open during continuous traffic. For active incoming links, a `Local` instance keeps a stream to the required gateway so the gateway can deliver messages. Invitations and peer checks can use short sessions.
- The source instance uses its ML‑DSA‑87 key to sign the packet type and version, sender and recipient key hashes, route, message UUID, expiration, and encrypted body. For UnitIO messages, the signature also covers the `signed_contract_hash` and revision. The gateway checks the signature, hop order, `Trust` with adjacent peers, authorization for each `Local` to use its gateway, expiration, and limits. It forwards the original packet unchanged.
- Each hop uses gRPC over TLS with certificate verification. The payload is encrypted between the endpoint instances using a standard authenticated encryption protocol. Signed connection data authenticates the recipient's encryption key. The gateway sees the routing header, while the final instance verifies the contract and decrypts the body. [gRPC channel security](https://grpc.io/docs/guides/auth/#supported-auth-mechanisms)
- The input instance verifies the sender signature, `Trust`, recipient, expiration, active contract revision with two verified signatures, and message UUID. Once the value is accepted into the queue, the instance delivers it to the designated `Input` MQTT topic. [Replay protection for signed requests](https://www.rfc-editor.org/rfc/rfc9421.html#section-7.2.2)

### Delivery acknowledgments

All federation messages that require delivery to a recipient use QoS 1 semantics. The final instance signs an acknowledgment after accepting the message into a durable queue. The acknowledgment returns along the reverse route. The sender checks the final instance signature and the acknowledged message UUID. An invitation receives a separate acknowledgment, and the owner's decision follows later. Acknowledgments and definitive rejections end the exchange without a further acknowledgment. [MQTT QoS levels](https://docs.oasis-open.org/mqtt/mqtt/v5.0/os/mqtt-v5.0-os.html)

The sender keeps unacknowledged packets in a durable queue. If the acknowledgment times out, it retries the same signed packet along the same route with increasing intervals between attempts while the overall TTL remains valid. The recipient records queue acceptance and the deduplication key `(sender instance_key_hash, message UUID)` in one operation. Until the TTL expires, it returns the same acknowledgment for a retry without enqueuing the message again. A definitive rejection, a blocked hop, or TTL expiry stops retries.

## Limits and temporary suspension

Federation limits apply to external exchange. Internal MQTT and instance limits are configured separately.

| Scope | What is limited |
| --- | --- |
| Connection | Number of channels, concurrent handshakes, packet sizes, and incoming request rates before expensive checks. |
| Discovery and synchronization | Page sizes, synchronization frequency, the number of `Pending` peers, and the number and retention time of pending invitations. Automatic `Global` discovery uses globally routable addresses only and verifies the address actually dialed. |
| External delivery | Message rates, bytes, queue depth, maximum TTL, and deduplication storage for each authenticated peer. |
| Transit | A separate low requests-per-second (RPS) limit for forwarded packets. The gateway accounts for traffic by authenticated neighbor and by approved `Local` instance when its signature confirms it is the source. |
| Control | A separate budget for control messages, acknowledgments, and rejections keeps responses available under load and limits their traffic. |

A one-off breach throttles traffic. Sustained external limit breaches, including transit RPS breaches, automatically move the responsible peer from `Trust` to `Pending` on the instance enforcing the limit and pause exchange. The peer receives `PeerRateLimitExceeded`. The `Owner` receives one suspension notification and sees the reason on the peer card. After review, the `Owner` restores `Trust` or selects `Blocked`. Synchronization of connection data preserves the local trust status.

Delivery errors are aggregated using stable log codes and templates. Dynamic identifiers are kept out of the log line text. The administrator sees error counts by type in the daily report.

Pricing, migration quotas, and load moderation are covered in [Monetisation](/roadmap/monetisation).

## Account migration

### Archive contents

- The `tar.gz` archive contains a format version and JSON for each entity. It carries the profile, settings, owned repos, references to repos in use, Units, groups, UnitIO and DataPipe settings and history, logs, dashboards, and local links whose two endpoints are in the archive.
- The archive includes the user's credentials for private repos needed for restoration. The export is stored encrypted and only the task owner can download it over HTTPS. The destination backend encrypts the repository credentials, environment, and Unit Storage again with its own key.
- Each Unit's state, server-side storage contents, user-defined `.env` values, and Unit-specific keys needed for its data carry over. The destination instance regenerates I/O Topics YAML, addresses, the Unit token, and other instance-specific `PU_*` values.

### Export and import

- The user downloads the archive from the source instance and uploads it to a destination instance running the same version, signing in with the same account key. Import streams and validates the archive before applying it. It restores private repo access, synchronizes repos, and verifies the recorded Git versions and `unit.yml`. It then restores entities and remaps references to new local UUIDs. The import reuses existing dashboard and DataPipe operations.
- After migration, owners create cross-instance links with new contracts that use the current instance and UnitIO identifiers. Cross-instance links are excluded from export and import. Revoking the original contract on the source instance stops delivery under it.
- Export and import use the existing `operation_tasks` table. When the task finishes, its owner receives a notification with a link to the result.

| `operation_tasks` field | Change |
| --- | --- |
| `task_type` | Add `ExportAccount` and `ImportAccount`. |
| `creator_uuid`, `status` | Reuse the task owner and the `Running`, `Success`, and `Error` statuses. |
| `result` | An archive download link, the import outcome, or the failure reason. |

### Switching Units to another instance

- For a regular `EnvUpdate`, the backend builds `.env` with the current instance's addresses and token. [Environment generation](/development-pepeunit/mechanics/alg-env)
- For a one-time full replacement, the `Creator` can upload a ready-made `.env` or a complete `env.json` file with all values, including `PU_*`. The backend validates the values against `unit.yml` and delivers `.env` through the environment update mechanism.
- Units keep running on the source instance until they switch. The destination instance prepares a complete environment with the new addresses and Unit token for the installed firmware version. The `Creator` uploads the file manually or confirms the switch for selected Units in the migration interface. In the app, the client uses sessions for the same account on both instances, and the source instance delivers the new environment.
- Firmware that supports migration accepts the token with the new Unit UUID, preserves the Unit's local state, switches HTTP and MQTT, and fetches the destination IO map. If the connection fails, the Unit restores its previous environment. The first state report on the destination confirms the switch. Other firmware uses the installation flow with the new environment.
