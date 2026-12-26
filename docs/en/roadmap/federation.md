# Instance federation

Federation links UnitIO across instances and brings public repositories into a shared catalog. A user can move their account and switch running Units to another instance.

Today, instances exchange public profiles, addresses, and repositories. UnitIO delivery works within a single instance. [Current federation](/development-pepeunit/mechanics/federation)

Keep the `unit.yml` contract and existing local links. The `peers`, catalog, and inter-server protocol formats can change. The new protocol has an explicit version.

## Instance key

The `Owner` creates the instance private key. The backend receives it through a read-only volume and derives the ML‑DSA‑87 public key. Every instance backup includes the private key. Restoring an instance reuses the same key.

The `instance_key_hash` is the SHA‑256 digest of the public key bytes in lowercase hex. It is the primary identifier for `Global` and `Local` instances in peer lookup, links, and routing. The domain provides a connection address and can change while links remain in place. Replacing the key creates a new identifier. A `Global` instance publishes the hash and public key at `GET /api/v1/instance`.

## Instances and trust

- A `Global` instance accepts gRPC connections at a public address. A `Local` instance initiates a bidirectional stream to one or more `Global` gateways listed in its signed connection data. A route selects one gateway for each `Local` endpoint.
- Only the `Owner` manages peers. The gateway `Owner` approves a `Local` connection. With the `Local` instance's permission, the gateway shares the `Local` instance's signed route announcement. Other instances use it to find a gateway and verify the endpoint.
- A route announcement is a signed snapshot of the data needed to connect. Its JSON contains the full public key and its fingerprint, the instance's own public URL or its gateway fingerprints, a revision, and an expiry. The instance signs the exact UTF-8 bytes of the JSON. The gRPC exchange carries those bytes and the signature in Protobuf fields. The route announcement and the UnitIO contract have separate revisions.
- Changing the address or gateway list, or extending the expiry, requires a new announcement revision. Synchronization accepts a newer announcement after checking its signature and expiry and verifying the endpoint through the announced route. Receiving the same revision and JSON bytes again leaves the record as it was. An older revision or different JSON with the same revision is rejected. On gRPC session startup, both peers prove possession of their keys by signing one-time challenges.
- The backend recomputes `instance_key_hash` and verifies the connection data signature. For a known peer, it compares the full public key with the stored key. If a different key is presented for the same hash, the backend rejects the request and preserves the record and its trust status.

| `peers` status | Rule |
| --- | --- |
| `Pending` | The peer is awaiting approval or suspended. The peer key and reachability can be checked. |
| `Trust` | The `Owner` approved exchange after checking the fingerprint through a trusted channel. The backend uses the stored key for subsequent connections. |
| `Blocked` | The `Owner` blocked exchange and selected a reason. |

**Changes to `peers`**

Each verified instance key has one peer record. In the local routing graph, `instance_key_hash` identifies a node and `relay_instance_key_hashes` connects a `Local` node to candidate `Global` gateways. The backend dials the selected gateway's `url`. A working route requires verified reachability and mutual `Trust` on each hop.

| Field | Requirement | Change |
| --- | --- | --- |
| `uuid` | Required. | Local primary key. |
| `instance_key_hash` | Required. | Unique key fingerprint. |
| `public_key` | Required. | Full ML‑DSA‑87 public key. |
| `url` | Required for `Global`. Empty for `Local`. | The instance's own public HTTPS base URL. It contains the scheme, an ASCII hostname, and an optional port. Peers can share an address. |
| `relay_instance_key_hashes` | At least one fingerprint for `Local`. An empty list for `Global` in V1. | The gateway fingerprints from the signed announcement. Look up a gateway's URL in its own `Trust` record. |
| `route_announcement` | Required. | The announcement's exact JSON bytes and its signature. The backend reads `url` and `relay_instance_key_hashes` from the JSON. |
| `state` | Populated after the first successful `GetInstance` call. | The latest instance profile in JSONB. |
| `icon_uuid` | Empty until `GetInstance` supplies an image. | Foreign key to the peer's local image in `icons`. |
| `trust_status` | Required. | Existing field. Rename `Blocking` to `Blocked`. |
| `block_reason` | Required for `Blocked`. Empty for other statuses. | Typed reason. |
| `create_datetime` | Required. | Time the backend added this verified peer. |
| `last_attempt_datetime` | Empty until the first reachability check starts. | When this instance started the latest reachability check. It uses `GetInstance` on a trusted session or `OpenInstance` when there is no working session. |
| `last_success_datetime` | Empty until the peer returns an authenticated response. | When this instance received the latest authenticated response from the peer being checked. On a relay route, the checked peer's response supplies this timestamp. |
| `last_ping` | Populated on `Success`. Cleared on `Timeout` or `Error`. | Duration of the endpoint reachability check over the route used, in milliseconds. The measurement covers the reachability check and ends at the authenticated gRPC response. |
| `consecutive_success_count` | Required. Starts at `0`. | Number of consecutive checks with status `Success`. Resets on `Timeout` or `Error`. Used in the peer overview. |
| `last_collection_status` | Empty until the first completed check. | `Success` when this instance receives an authenticated response from the checked peer, `Timeout` when the wait expires, or `Error` for a transport or key verification failure. |
| `last_collection_error` | Populated when the check returns a code. Cleared on successful exchange. | Error or refusal code, such as `FederationDisabled` or `NoCommonVersion`. |

When blocking a peer, the `Owner` selects `ExcessiveLoad`, `AbnormalTraffic`, `SuspectedFraud`, or `Other` on its card.

## Repository catalog synchronization

1. Each instance selects the public Repos it publishes to the federation. `ListRepositories` returns `repository_url` and `platform` for each entry. It streams pages with negotiated gRPC compression.
2. `Admin` and `Owner` can block and unblock a Repo on their own instance. The backend checks the local block when a user creates a Unit from the Repo and refuses creation while the block is active.
3. Blocked Repos are removed from `ListRepositories` and its response cache immediately, including Repos discovered through another peer. The block status is stored only in the local `repo` record. Each receiver controls its own publication and blocking decisions even when a Repo disappears from another instance's response.
4. The receiver stores catalog entries in `repo` by normalized URL. When the record already exists, receiving it again preserves the local block.
5. Each instance fetches repository contents, branches, releases, and artifact links directly from the Git platform. A background refresh of a private Repo uses valid credentials a user has saved on that instance. The backend skips the refresh until valid credentials are available. For manual synchronization, the requesting user supplies their own credentials. [Private Repo](/user/repo#private-repo)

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

1. Participants sign in on their respective instances. Before the contract is signed, the instances exchange signed attestations of the owner and their public key for the selected `Output` and `Input`. The flow is the same for one account on both instances and for two different accounts.
2. The contract JSON records the `proposal_uuid`, `revision`, instance and owner key fingerprints, both UnitIO UUIDs, the `Output → Input` direction, schema version, and delivery rules. The output owner signs the exact UTF‑8 bytes in the client.
3. The input instance checks the signature and compatibility against `unit.yml` before sending a notification. A definite incompatibility returns `UnitYamlIncompatible` to the initiator automatically without exposing the private schema. If compatible, the input owner rejects the request with a typed reason or signs the same bytes with their key.
4. The input instance stores the contract with both signatures and enables receipt. The output instance verifies the response, stores the same contract, and enables sending. Repeating a decision for the same revision returns the recorded result. Decisions for outdated revisions are rejected.
5. A contract change requires the next revision number and two new signatures. Either owner can sign a revocation. Revocation disables the link and closes that revision for delivery.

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
| `contract` | `External`. | JSONB with the signed document, keys, signatures, and decision on the proposal. |
| `status` | `External`. | `Pending`, `Active`, `Rejected`, or `Revoked`. The router selects `Active` links, which require both verified signatures. |

- For `Internal`, the pair of `output_uuid` and `input_uuid` is unique.
- For `External`, exactly one local UnitIO FK is populated. Read `remote_instance_key_hash` and `remote_unit_io_uuid` from the verified contract.
- Store the signed JSON as a string in `contract.payload`. Verify signatures over the original bytes of that string. Read `proposal_uuid` and `revision` from `payload`.
- The same `contract` holds the owners' public keys and signatures. Check the key fingerprints against `payload`. Keep any rejection reason or signed revocation in the same record.
- A unique index on `remote_instance_key_hash` and `proposal_uuid` from `contract.payload` locates the contract row. Apply a new revision after agreement. Reject a repeat of the same revision with different bytes.

The local router loads `Internal` links with two local endpoints. The external router loads active `External` links and looks up the remote instance through the `peers.instance_key_hash` index. Delivery requires mutual `Trust` with the remote endpoint. If reachability or `Trust` is lost, delivery pauses and the contract remains stored.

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
- The source instance uses its ML‑DSA‑87 key to sign the packet type and version, sender and recipient key hashes, route, message UUID, expiration, and encrypted body. For UnitIO messages, the signature also covers the contract's `proposal_uuid` and `revision`. The gateway checks the signature, hop order, `Trust` with adjacent peers, authorization for each `Local` to use its gateway, expiration, and limits. It forwards the original packet unchanged.
- Each hop uses gRPC over TLS with certificate verification. The payload is encrypted between the endpoint instances using a standard authenticated encryption protocol. Signed connection data authenticates the recipient's encryption key. The gateway sees the routing header, while the final instance verifies the contract and decrypts the body. [gRPC channel security](https://grpc.io/docs/guides/auth/#supported-auth-mechanisms)
- The input instance verifies the sender signature, `Trust`, recipient, expiration, and message UUID. For UnitIO it finds the contract by sender fingerprint and `proposal_uuid`, then checks the active revision and both signatures. Once the value is accepted into the queue, the instance delivers it to the designated `Input` MQTT topic. [Replay protection for signed requests](https://www.rfc-editor.org/rfc/rfc9421.html#section-7.2.2)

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

After migration, owners create cross-instance links with new contracts that use the current instance and UnitIO identifiers. Revoking the original contract on the source instance stops delivery under it.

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
