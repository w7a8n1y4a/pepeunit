# Instance federation

Federation links UnitIO across instances and synchronizes repository catalogs. A user can move their account and switch running Units to another instance.

Today, instances exchange public profiles, addresses, and repositories. UnitIO delivery works within a single instance. [Current federation](/development-pepeunit/mechanics/federation)

Keep the `unit.yml` contract and existing local links. The `peers`, catalog, and inter-server protocol formats can change. The new protocol has an explicit version.

## Instance time

- At startup, the backend uses host UTC until its first successful synchronization with the NTP Pool (`pool.ntp.org`). It then advances the last NTP timestamp with a monotonic clock.
- `SyncInstanceTime` starts after the `Owner` registers. It then runs at startup with an `Owner` and once an hour. Store the `Owner` UUID in `operation_tasks.creator_uuid`. The task status goes only to the operation journal. On success, the backend writes UTC to `instance_settings.last_successful_time_sync_datetime`. The field is read-only and empty until the first successful synchronization.
- On failure, the task records `Error` and keeps the last successful synchronization timestamp. The backend keeps using its current UTC source.
- The shipped default uses the project's NTP Pool zone. Operators can select a different NTP server. [NTP Pool vendor guidelines](https://www.ntppool.org/en/vendors.html)

## Instance key

The `Owner` creates the instance private key. The backend receives it through a read-only volume and derives the ML‑DSA‑87 public key. Every instance backup includes the private key. Restoring an instance reuses the same key.

The `instance_key_hash` is the SHA‑256 digest of the public key bytes in lowercase hex. It is the primary identifier for `Global` and `Local` instances in peer lookup, links, and routing. The domain provides a connection address and can change while links remain in place. Replacing the key creates a new identifier. The full public key is exchanged through `OpenInstance` on first contact. Known peers use the key stored in `peers`.

## Instances and trust

- A `Global` instance accepts gRPC connections at a public address. A `Local` instance initiates a bidirectional stream to its chosen `Global` gateways. A route selects one gateway for each `Local` endpoint.
- Only the `Owner` manages trust. During the first `OpenInstance`, both endpoints exchange public keys, check fingerprints, and verify signatures on one-time challenges. A key mismatch preserves the existing record and trust status.
- A new address or gateway becomes usable after `OpenInstance` confirms the same key. The peer record keeps its `Trust` and UnitIO contracts. A replacement key creates a separate `Pending` peer and requires a new trust decision and new contracts.

| `peers` status | Rule |
| --- | --- |
| `Pending` | The peer is awaiting approval or suspended. The peer key and reachability can be checked. |
| `Trust` | The `Owner` approved exchange after checking the fingerprint through a trusted channel. The backend uses the stored key for subsequent connections. |
| `Blocked` | The `Owner` blocked exchange and selected a reason. |

### Trusted sessions

- Each side signs a fresh single-use JWT with its ML‑DSA‑87 key to open the stream. The token carries `jti`, the signer and recipient fingerprints (`iss` and `aud`), the protocol version, and issue and expiry times (`iat` and `exp`). It can be presented for 15 minutes. [ML‑DSA in JOSE](https://www.rfc-editor.org/rfc/rfc9964.html#section-8.1.4.3)
- The caller sends its token in request metadata and the recipient sends its token in initial response metadata. Each token stays on its own hop. The backend verifies the signature against the key in `peers` and checks the token purpose, recipient, version, expiry, and current `Trust`. On first acceptance it atomically records the `jti` and expiry in memory. It rejects a repeated `jti`.
- Token expiry governs stream admission. An open stream stays available while the connection works and mutual `Trust` holds. Reconnection uses new tokens. Loss of `Trust` closes the stream immediately. Use `OpenInstance` for first contact, to recheck a route, or to select another version.

### Connection and commands

Each pair of neighbors uses one HTTP/2 connection over TLS and one bidirectional gRPC stream, `ExchangeUnitIO`, for commands, responses, and UnitIO data. HTTP/2 PING checks the connection while it is idle. If the connection drops, the peers reopen the stream. The UnitIO packet deadline comes from its own `expires_at`. [gRPC keepalive](https://grpc.io/docs/guides/keepalive/)

If two `Global` instances open streams simultaneously, they keep the first authenticated stream registered by the instance with the lower `instance_key_hash`. That instance tells its peer which stream it kept.

| RPC or command | Requires `Trust` | Purpose |
| --- | --- | --- |
| `OpenInstance` | No | First contact, key and route verification, and protocol version selection. |
| `GetInstance` | Yes | Instance profile for the hourly poll. The response omits the key and fingerprint. |
| `NegotiateUnitIOLink` | Yes | Send an `Output → Input` proposal signed by the initiator and return the contract signed by both owners. |
| `ExchangeUnitIO` | Yes | Opens the bidirectional stream for commands, responses, and UnitIO data. |
| `ListPeers` | Yes | Known routes to peers. |
| `ListRepositories` | Yes | All public and private Repos in the local catalog except blocked Repos. |
| `SearchUnits` | Yes | Unit search. |
| `ListUnitIO` | Yes | A Unit's inputs and outputs. |
| `SearchUsers` | Yes | User search. |

`OpenInstance` and `ExchangeUnitIO` are gRPC calls. The other entries are commands carried in the working stream. For first contact with a `Local` endpoint, the gateway forwards `OpenInstance` along its open stream to that endpoint. On relay routes, commands and responses share a request ID. The endpoints verify the other endpoint's signature over the command name, request ID, both endpoint fingerprints, and message content.

The response confirms that the command was processed. If it is lost, the sender retries the command with the same ID within the applicable limits. `GetInstance` uses the next scheduled poll.

- The hourly poll sends `GetInstance` over the working stream to check availability and retrieve the profile of peers with `Trust`. It uses `OpenInstance` to check the key and availability of `Pending` peers.
- The hourly poll uses `ListPeers` to discover routes. Each record describes a `Trust` peer that responded within 72 hours and contains `instance_key_hash` and `url` for `Global`, or `instance_key_hash` and `relay_instance_key_hashes` for `Local`.
- `ListPeers` and `ListRepositories` return the complete cached list in one request. The receiver reads records in batches over the working stream under the same request ID until the response ends.
- Check new or changed routes with `OpenInstance` and the expected fingerprint. For `Local`, its `Global` gateway forwards the request and the `Local` endpoint signs the response. A new peer becomes `Pending` after verification. Candidates stay in a bounded in-memory buffer until checked. Only the checked endpoint's response to a scheduled check updates `last_success_datetime`.
- The local cleanup job removes peers after 72 hours without an authenticated response to the scheduled check. It uses `GetInstance` for `Trust` and `OpenInstance` for `Pending`. For a peer that has yet to reply, the period starts at `create_datetime`. `Blocked` peers are excluded from polling and automatic cleanup. Their records stay in `peers` until the `Owner` changes the status.

**Changes to `peers`**

Each verified instance key has one peer record. In the local routing graph, `instance_key_hash` identifies a node and `relay_instance_key_hashes` connects a `Local` node to candidate `Global` gateways. The backend dials the selected gateway's `url`. A working route requires verified reachability and mutual `Trust` on each hop.

| Field | Requirement | Change |
| --- | --- | --- |
| `uuid` | Required. | Local primary key. |
| `instance_key_hash` | Required. | Unique key fingerprint. |
| `public_key` | Required. | Full ML‑DSA‑87 public key. |
| `url` | Required for `Global`. Empty for `Local`. | The instance's own public HTTPS base URL. It contains the scheme, an ASCII hostname, and an optional port. Peers can share an address. |
| `relay_instance_key_hashes` | At least one fingerprint for `Local`. An empty list for `Global` in V1. | The fingerprints of the `Local` instance's gateways. Look up each gateway's URL in its own `Trust` record. |
| `state` | Populated after the first successful `GetInstance` call. | The latest instance profile in JSONB. |
| `icon_uuid` | Empty until `GetInstance` supplies an image. | Foreign key to the peer's local image in `icons`. |
| `trust_status` | Required. | Existing field. Rename `Blocking` to `Blocked`. |
| `block_reason` | Required for `Blocked`. Empty for other statuses. | Typed reason. |
| `create_datetime` | Required. | Time the backend added this verified peer. |
| `last_attempt_datetime` | Empty until the first reachability check starts. | When this instance started the latest `OpenInstance` or `GetInstance` reachability check. |
| `last_success_datetime` | Empty until the peer returns an authenticated response to a check. | Time of the last response from the endpoint peer to `GetInstance` for `Trust` or `OpenInstance` for `Pending`. |
| `last_ping` | Populated on `Success`. Cleared on `Timeout` or `Error`. | Duration of the endpoint reachability check over the route used, in milliseconds. The measurement covers the reachability check and ends at the authenticated gRPC response. |
| `consecutive_success_count` | Required. Starts at `0`. | Number of consecutive checks with status `Success`. Resets on `Timeout` or `Error`. Used in the peer overview. |
| `last_collection_status` | Empty until the first completed check. | `Success` when this instance receives an authenticated response from the checked peer, `Timeout` when the wait expires, or `Error` for a transport or key verification failure. |
| `last_collection_error` | Populated when the check returns a code. Cleared on successful exchange. | Error or refusal code, such as `FederationDisabled` or `NoCommonVersion`. |

When blocking a peer, the `Owner` selects `ExcessiveLoad`, `AbnormalTraffic`, `SuspectedFraud`, or `Other` on its card.

## Repository catalog synchronization

1. `ListRepositories` returns all public and private Repos in the local `repo` table except blocked Repos.
2. Each Repo entry contains only `repository_url`, `platform`, and `is_public_repository`.
3. `Admin` and `Owner` can block and unblock Repos on their own instance. The local `repo` record holds the block status. A block prevents Unit creation from that Repo and immediately removes it from the `ListRepositories` cache.
4. The receiver stores each Repo by normalized URL. Receiving the same entry again preserves its local block.
5. Each instance fetches Repo contents, branches, releases, and artifacts from the Git platform. Private Repo credentials belong to the user who added them. Manual synchronization uses that user's credentials. Background synchronization uses suitable credentials from local storage. Other users access the Repo with their own credentials. [Private Repo](/user/repo#private-repo)

The REST API always reads peer profiles, statuses, and routes from the local `peers` table and the Repo catalog from the local `repo` table. Synchronization updates those records in a separate background job.

## Unit visibility changes

- Remove `visibility_level` and `Permission` for Unit and UnitIO. The catalog of Units and their regular IOs is open without signing in. Federated search shows the same basic cards.
- A Unit card shows the UUID, name, image, public repository name, and online status. An IO card shows the UUID, name, and type. An `Input` accepts values and an `Output` sends them.
- Among users, only the `Creator` has direct access to IO values, schemas, MQTT topics, full state, firmware version, ENV, storage, and DataPipe. The `Creator` changes settings, including `is_rewritable_input`.

## Images

The server generates default images. Where replacement is available, the authorized user can upload a custom image.

| Entity | Default image input | Who can replace the image |
| --- | --- | --- |
| Instance | Instance public-key fingerprint (`instance_key_hash`). | The instance `Owner`. |
| Repository (Repo) | Normalized repository URL. | Custom uploads are unavailable. |
| Unit | Unit UUID. | The Unit `Creator`. |
| User | User's public-key fingerprint. | The user, in their own profile. |

### Images over gRPC

| Method | Image handling |
| --- | --- |
| `GetInstance` | Returns the image bytes with the instance profile during the hourly poll. The receiver stores the bytes in `icons.image_bin` and links the image through `peers.icon_uuid`. |
| `ListRepositories` | Returns catalog entries only. The receiver generates each Repo image from its normalized URL and links it through `repo.icon_uuid`. |
| `SearchUnits` | Each Unit card includes the bytes of its uploaded or default image. |
| `SearchUsers` | Each user card includes the bytes of their uploaded or default image. |

For `SearchUnits` and `SearchUsers`, the backend returns the page of cards and images in one REST response. Image bytes count toward the page size limit.

### Reading local images over REST

| Method | Response |
| --- | --- |
| `GET /icons/{uuid}` | The bytes of one image from `icons`, looked up by UUID. |
| `GET /icons` | A binary response with the UUID and image bytes for each matching UUID in the request. The number of requested UUIDs and the response size are limited. |

Both methods require a valid user token in `x-auth-token`. Shared HTTP caching is disabled for REST responses containing image bytes.

### Storage and cleanup

- Creating or replacing an entity's image creates a new `icons` record with its own image UUID, even when two images have identical contents.
- The backend saves the `icons` record and the `icon_uuid` reference in one transaction. Foreign keys preserve referential integrity during concurrent operations.
- Replacing an image or deleting an entity removes the old reference. A background job checks references from `instance_settings`, `users`, `units`, `repo`, and `peers` and deletes unreferenced images.

## Links section

The top-level menu includes Federation (formerly Network), Repositories, Units, and Links.

Links brings local and cross-instance links together. The form lets the user select the sending `Output` and receiving `Input` by UUID, with separate instance and IO search for each endpoint. On wide screens, the output selector is on the left and the input selector is on the right. A cross-instance request appears in the input owner's notifications. An active `Link` delivers values from the specified output to the specified input.

## UnitIO link between instances

1. The output owner selects the `Output` and `Input`. The instances verify the owners of those UnitIOs and their public keys. The output owner signs the contract JSON in the client. The output instance stores the proposal as `Pending` and sends it through `NegotiateUnitIOLink`.
2. The input instance checks the signature and compatibility against `unit.yml`. An incompatibility returns `UnitYamlIncompatible` without exposing the private schema. When validation succeeds, the instance stores the proposal as `Pending` and notifies the input owner.
3. The input owner signs the same JSON if they want to establish the link. The input instance verifies both signatures, saves the completed contract as `Active`, and sends it back through `NegotiateUnitIOLink`.
4. The output instance finds the `Pending` record by `proposal_uuid`, checks the JSON against its original proposal, verifies both signatures, sets `Active`, and notifies the initiator. Retrying the same request leaves the record in its current state.

Each instance acknowledges a `NegotiateUnitIOLink` command after storing the proposal or contract. The sender retries the same command with the same `proposal_uuid` until acknowledged. On reconnect, the output retries its `Pending` proposals. If the input already holds the completed contract, it returns it again. Each state change and notification occurs once.

### Contract and link deletion

- The contract is immutable and has no expiry. Its JSON holds `proposal_uuid` and two endpoints, `Output` and `Input`. Each endpoint contains the instance key fingerprint, Unit UUID, UnitIO UUID, and owner key fingerprint. Both owners sign the exact UTF‑8 bytes of the same JSON.
- Either owner can delete the record from `links` on their own instance. Delivery stops on that end immediately and queued packets are canceled.
- Creating a link between the same endpoints again requires a new `proposal_uuid` and two signatures.

### Link storage

The link type follows `remote_instance_key_hash`. An empty value identifies an `Internal` link, and a populated value identifies an `External` link.

| `links` field | Required when | Constraints |
| --- | --- | --- |
| `uuid` | Both link types. | Local record UUID and primary key. |
| `creator_uuid` | Both link types. | FK to `users.uuid` with `ON DELETE CASCADE`. For `Internal`, the creator of the link. For `External`, the owner of the local endpoint. |
| `output_uuid` | `Internal`, or `External` with a local output. | FK to `units_io.uuid` with `ON DELETE CASCADE`. The UnitIO must be an `Output`. Empty for an `External` link with a remote output. |
| `input_uuid` | `Internal`, or `External` with a local input. | FK to `units_io.uuid` with `ON DELETE CASCADE`. The UnitIO must be an `Input`. Empty for an `External` link with a remote input. |
| `remote_instance_key_hash` | `External`. | Remote endpoint instance fingerprint from the contract. Used to find `peers.instance_key_hash`. Stored without an FK to `peers` so the contract survives peer removal. |
| `remote_unit_io_uuid` | `External`. | Remote endpoint UUID from the contract. It identifies the remote `Input` when `output_uuid` is set and the remote `Output` when `input_uuid` is set. |
| `contract` | `External`. | JSONB with the signed document and the owners' public keys and signatures. |
| `status` | `External`. | `Pending` or `Active`. The router selects `Active` links, which require both verified signatures. |
| `last_delivery_error` | Optional for `External`. | Latest delivery error code. Clears on the next successful delivery. |

- For `Internal`, the pair of `output_uuid` and `input_uuid` is unique.
- For `External`, exactly one local UnitIO FK is populated. Read `remote_instance_key_hash` and `remote_unit_io_uuid` from the verified contract.
- Store the signed JSON as a string in `contract.payload`. Verify signatures over the original bytes. Read `proposal_uuid` from `payload`.
- Check the owners' public key fingerprints against `payload`.
- A unique index on `remote_instance_key_hash` and `proposal_uuid` from `contract.payload` locates the contract row.

## Transport and routing

### Route selection

- The backend reads a value from the `Output` MQTT topic and finds its links. If the `Input` is on the same instance, delivery uses local MQTT. An `Input` on another instance requires an active contract.
- Resolve the destination and candidate paths from local `peers` records. Select the route locally using known addresses, gateways, and the state of trusted connections.
- Two `Global` endpoints connect directly. Relay paths have a `Local` instance at one or both ends. Select an available `Global` from the `Local` instance's list. For two `Local` instances, prefer a shared gateway. Otherwise select one gateway on each side.
- A route has at most two `Global` instances. Before forwarding a command or packet, check that instance fingerprints do not repeat on the route. Delivery requires mutual `Trust` between the endpoints and a trusted session on every hop. If a hop fails, select another permitted path when available. Delivery pauses while there is no permitted path, and the contract remains stored.

The first protocol version supports five route shapes in both directions.

| Route | Delivery |
| --- | --- |
| `Global ↔ Global` | Direct bidirectional gRPC channel between the instances. |
| `Local ↔ Global` | The `Global` endpoint is the `Local` instance's own gateway. |
| `Local ↔ Global ↔ Global` | The `Local` instance's gateway connects directly to the `Global` endpoint. |
| `Local ↔ Global ↔ Local` | The shared gateway forwards the packet to the receiving `Local` instance's stream. |
| `Local ↔ Global ↔ Global ↔ Local` | The two `Local` gateways connect directly. The receiving gateway forwards the packet to the recipient's stream. |

### Sending and receiving

```proto
rpc ExchangeUnitIO(stream UnitIOFrame) returns (stream UnitIOFrame);
```

- Values and QoS 1 responses use the open `ExchangeUnitIO` stream. On a relay route each hop uses its own stream.
- TLS protects each hop. Relays can read the value. The output instance's signature protects packet integrity.
- A data packet or QoS 1 response carries the signed bytes and signature. The recipient verifies the original bytes and then decodes them.

1. The output instance checks `Active` and `Trust` with the input instance. Its ML‑DSA‑87 signature covers packet type and version, both instance fingerprints, route, message UUID, issue and expiry times, `proposal_uuid`, and the value.
2. Each relay matches its neighbors against trusted sessions and checks the route, transit permission, expiry, size, and limits. It forwards the original packet unchanged.
3. The input instance checks the sender signature, `Trust`, recipient, and expiry. It finds the active contract and permitted `Input` by sender fingerprint and `proposal_uuid`. The owners' signatures were verified when establishing the link.
4. The input instance validates the value against the `Input` rules and checks external traffic limits. It queues the value in memory and registers the deduplication key `(sender instance_key_hash, message UUID)` in one operation. The value follows standard `Input` processing, including resource accounting and DataPipe. The backend rechecks `Active` and expiry before publishing. For acknowledged delivery it publishes to the `Input` MQTT topic with QoS 1 and waits for the broker's `PUBACK`. [MQTT QoS 1](https://docs.oasis-open.org/mqtt/mqtt/v5.0/os/mqtt-v5.0-os.html#_Toc3901234)

### Packet deadline

Data packets and QoS 1 responses each have their own signed `issued_at` and `expires_at`, as UTC Unix timestamps in milliseconds. `expires_at` is later than `issued_at` by at most 20 seconds. The issue time can lead the recipient's clock only within the allowed tolerance. Every hop drops expired frames. The data packet keeps its deadline in the queue and on retry.

### Acknowledgments and retries

- The input instance creates the response before the data packet expires. It signs the status, original packet UUID, `proposal_uuid`, both instance fingerprints, and the response timestamps. It sends `Success` after the MQTT broker acknowledges publication to the `Input` topic. The Unit can send its own acknowledgment over a separate reverse UnitIO link. The federation response follows the reverse route through the `ExchangeUnitIO` streams.
- The input checks for the link before every response, including retries. If it finds no record, it returns `LinkDeleted`. The output verifies the input endpoint's signature, pending packet UUID, and `proposal_uuid`. The response must have been issued before the packet's deadline and arrive before its own `expires_at`.
- On a verified `LinkDeleted`, the output saves the code in `last_delivery_error` on the existing link.
- If the first attempt times out, the output retries once before the packet's `expires_at`, using the same UUID, deadline, and value. It uses another permitted route when available and signs the packet with the new route. Otherwise it uses the original route. The input waits for the same publication result on a retry or reuses the result already stored in memory. It responds along the reverse path of that attempt.
- The output waits for a valid response until the original packet's `expires_at` plus 20 seconds. The first verified response ends the wait. Sessions, bounded queues, pending packet UUIDs, and deduplication records live in Rust process memory. Queues, pending UUIDs, and deduplication records survive reconnects until their deadlines. Restarting the process clears all of this state.

### Delivery statuses and errors

| Code | Where it originates | When it applies |
| --- | --- | --- |
| `Success` | Input response. | The MQTT broker acknowledged publication to the `Input` topic. The output clears `last_delivery_error`. |
| `LinkDeleted` | Input response. | The input has no link record. The output records the error in `last_delivery_error`. |
| `LinkNotActive` | Input response. | The input record exists and the link is still `Pending`. |
| `UnitIoStateInvalid` | Input response. | The value failed validation for the `Input`. |
| `BufferFull` | At the output or in the input response. | The delivery queue is full. |
| `PeerRateLimitExceeded` | At the output or in the input response. | External traffic exceeded its rate or volume limit. |
| `MqttPublishFailed` | Input response. | Publication to the `Input` topic failed. |
| `PacketExpired` | On any hop. | The frame expired. The instance stops processing it. |
| `AckTimeout` | At the output. | The output sent a QoS 1 packet and received no valid response before the wait ended. |

For an existing link, the output records the final error in `links.last_delivery_error`. Packets and acknowledgments stay in memory.

## Limits and temporary suspension

Federation limits apply to external exchange. Internal MQTT and instance limits are configured separately.

| Scope | What is limited |
| --- | --- |
| Connection | Number of channels, concurrent handshakes, packet sizes, and incoming request rates before expensive checks. |
| Discovery and synchronization | Search page sizes, synchronization frequency, the number of `Pending` peers, and the number and retention time of pending link proposals. Outbound connections to `Global` can use public IP addresses only. |
| External delivery | Message rates, bytes, queue depth, maximum TTL, and deduplication storage for each authenticated peer. |
| Transit | A separate low requests-per-second (RPS) limit for forwarded packets by authenticated neighbor on `ExchangeUnitIO`. |
| Control | A separate budget for control messages and QoS 1 responses keeps them available under load and limits their traffic. |

A one-off breach throttles traffic. Sustained external limit breaches, including transit RPS breaches, automatically move the responsible peer from `Trust` to `Pending` on the instance enforcing the limit and pause exchange. Requests affected by the limit receive `PeerRateLimitExceeded`. The `Owner` can restore `Trust` or select `Blocked`. Synchronization of connection data preserves the local trust status.

Delivery errors are aggregated using stable log codes and templates. Dynamic identifiers are kept out of the log line text.

Pricing, migration quotas, and load moderation are covered in [Monetisation](/roadmap/monetisation).

## GetInstance response example

This example shows a `Global` profile in JSON. The gRPC response uses Protobuf. The verified connection and endpoint key identify the instance. The license, feature flags, and lists of supported and deprecated protocol versions are required. The Telegram bot and contacts are included when configured. The `url` field is absent for `Local`.

```json
{
  "url": "https://a.example",
  "version": "1.7.0",
  "description": "Instance for home devices",
  "license": "AGPL-3.0-only",
  "swagger": "https://a.example/docs",
  "telegram_bot": "https://t.me/pepeunit_example_bot",
  "contacts": {
    "email": "owner@a.example",
    "telegram": "@pepeunit_example_owner"
  },
  "latitude": null,
  "longitude": null,
  "supported_protocol_versions": [
    "V1"
  ],
  "deprecated_protocol_versions": [],
  "feature_flags": {
    "pu_ff_datapipe_enable": true,
    "pu_ff_federation_enable": true,
    "pu_ff_notification_enable": true,
    "pu_ff_telegram_bot_enable": true
  },
  "settings": {
    "pu_datapipe_default_last_value_enable": true,
    "pu_datapipe_limit_unit_io_per_one_panel": 10,
    "pu_instance_cipher_max_length": 1000000,
    "pu_instance_http_connect_timeout": 15.0,
    "pu_instance_http_timeout": 30.0,
    "pu_instance_max_pagination_size": 100,
    "pu_instance_max_state_size": 4096,
    "pu_instance_repo_min_interval_sync": 10,
    "pu_instance_unit_state_send_interval": 60,
    "pu_instance_user_auth_token_expiration": 604800,
    "pu_instance_user_max_count": 1024,
    "pu_mqtt_client_max_bytes_rate": "4MB/s",
    "pu_mqtt_client_max_messages_rate": "30000/s",
    "pu_mqtt_keepalive": 60,
    "pu_mqtt_max_client_connection_rate": "100/s",
    "pu_mqtt_max_client_id_len": 512,
    "pu_mqtt_max_clients": 8192,
    "pu_mqtt_max_len_message_queue": 128,
    "pu_mqtt_max_payload_size": 256,
    "pu_mqtt_max_qos": 2,
    "pu_mqtt_max_topic_alias": 128,
    "pu_mqtt_max_topic_levels": 5,
    "pu_mqtt_host": "a.example",
    "pu_mqtt_secure": true,
    "pu_mqtt_port": 8883,
    "pu_time_window_sizes": [60, 300, 600, 900, 1200, 1800, 2400, 3600, 7200, 10800, 14400, 21600, 43200, 86400]
  },
  "state": {
    "instance_datetime": "2026-12-25T09:00:00Z",
    "last_successful_start_datetime": "2026-12-25T08:30:00Z"
  },
  "metrics": {
    "user_count": 12,
    "repo_count": 6,
    "unit_count": 24,
    "unit_io_count": 72,
    "internal_link_count": 8,
    "external_link_count": 3,
    "trust_peer_count": 3,
    "pending_peer_count": 1,
    "blocked_peer_count": 1
  }
}
```

- `user_count` counts all local users, including `Admin` and `Owner`.
- `repo_count` counts all Repos in the local database, including public, private, and blocked Repos.
- `unit_count` and `unit_io_count` count all Units and all UnitIO on the instance, respectively.
- `internal_link_count` and `external_link_count` count all internal and external rows in `links`, respectively.
- `trust_peer_count`, `pending_peer_count`, and `blocked_peer_count` count the stored keys by `Trust`, `Pending`, and `Blocked` in the local `peers` table.

[REST exchange between instances before 1.7.0](/development-pepeunit/mechanics/federation)

## Account migration

| Method | Action |
| --- | --- |
| `POST /api/v1/account/export` | Starts `ExportAccount` and returns the encrypted archive in the response to the current request. |
| `POST /api/v1/account/import` | Accepts the file and export key as required inputs. Starts an `ImportAccount` task after receiving them. |

- Both methods require a user token in `x-auth-token`.
- Use the existing columns in `notifications` and `operation_tasks`. `ExportAccount` and `ImportAccount` are new values for `task_type`.
- Limit the encrypted file to 10 MiB.
- Limit the unpacked data to 10 MiB.
- Each account can run one export or import at a time. Return `429 AccountMigrationAlreadyRunning` if it already has an active operation.
- Each instance can run up to 10 exports and imports in total. Return `503 InstanceMigrationLimitExceeded` if all slots are occupied.
- Check the account limit first and then the instance limit before reading data or accepting the upload. The slot stays occupied until the download or import task finishes.
- Use bounded in-memory buffers. A transfer interruption or timeout releases resources.

### Export from the source instance

- **Export account** builds a `tar.gz` containing JSON with `format_version`. The archive contains no source account ID, public key, or key fingerprint.
- Encrypt the `tar.gz` bytes with AES‑256‑GCM in a [binary CMS container](https://www.rfc-editor.org/rfc/rfc5084.html), using a fresh random key per export. The file can be decrypted locally with [OpenSSL CMS](https://docs.openssl.org/3.5/man1/openssl-cms/).
- Generate the archive on demand and return it as an HTTPS download with `Cache-Control: no-store`. The server retains no file or download link.
- In `operation_tasks`, `ExportAccount` records the requester, start, completion, and status. Before completing a successful download, store an ordinary personal notification with the filename and key.
- Put the key in plaintext in the personal notification text and deliver it through the recipient's configured channels, including Telegram. Keep the key out of `operation_tasks` and logs. If personal notifications are unavailable, fail the export before sending the archive.

### Archive contents

- Profile, settings, Units, and dashboards.
- UnitIO, their settings, and saved latest values.
- Repos used by exported Units, with their URLs, Git platforms, required branches, tags, exact Git revisions, release asset details, and private Repo credentials.
- Latest Unit state, Unit Storage, user-defined environment values, and the Unit keys `PU_SECRET_KEY` and `PU_ENCRYPT_KEY`.
- Local links whose endpoints are both included.
- DataPipe settings and data, logs, and other ClickHouse data are excluded. [Separate UnitIO history export](/user/datapipe/import)

### Import on the destination instance

- The client submits the archive and key. The server decrypts the file in memory and runs `ImportAccount` for the requester.
- Before writing, verify ciphertext integrity, unpacked size, schema version, references, and limits.
- Check Git access and synchronize Repos to the required revisions. Verify `unit.yml` and release assets.
- Assign new UUIDs to new entities. UUIDs from the file serve only to remap references.
- The destination encrypts Repo credentials, environment values, and Unit Storage with its own key.
- Preserve Unit data keys, fill in the destination's `PU_*` variables, and issue a new `PU_AUTH_TOKEN`.
- Commit all changes and the `Success` status in one transaction. A validation failure or write conflict leaves the data untouched and records `Error`.
- `operation_tasks` records the requester, status, and result. On `Success`, report added and updated Repos and counts of Units, UnitIO, dashboards, and links. On `Error`, report the reason, such as a decryption or Repo synchronization failure.
- Show the result in the standard notification table. Send the same table to Telegram when enabled.

After migration, owners create cross-instance links with new contracts that use the current instance and UnitIO identifiers. To stop delivery through the old links, the owner deletes them from `links` on the source instance.

### Switching Units to another instance

The `Creator` starts the switch manually. They download the Unit's complete `.env` from the destination instance and save it on the source instance for the running Unit, including the destination's `PU_*` values. [Environment generation](/development-pepeunit/mechanics/alg-env)

The optional `cipher_env_override` column in `units` stores the complete encrypted `.env` for one delivery.

| Method on the source instance | `Creator` action |
| --- | --- |
| `POST /api/v1/units/{uuid}/env/override` | Validates the complete `.env` format and required fields, then saves it in `cipher_env_override`. |
| `DELETE /api/v1/units/{uuid}/env/override` | Clears `cipher_env_override` and cancels pending delivery. |

- The Unit card shows whether a one-shot `.env` is pending and lets the `Creator` remove it.
- The `Creator` sends the usual `EnvUpdate` over MQTT. The Unit fetches its `.env` with the usual `GET /api/v1/units/{uuid}/env` and its Unit token.
- If `cipher_env_override` contains a file, the backend returns the saved `.env` in response to the Unit's request. It reads and clears the column in one transaction. If the column is empty, the backend generates the regular `.env` on demand.
- The Unit's first state report on the destination confirms the switch. To send the file again, the `Creator` uploads the one-shot `.env` and sends `EnvUpdate` again.
