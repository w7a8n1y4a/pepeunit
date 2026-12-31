# Instance federation

In 1.8, instances exchange profiles, addresses, and lists of public repositories over gRPC. The `pu_ff_federation_enable` flag in [instance settings](/deployment/instance-settings#flags) controls this exchange. The app reads data over REST after signing in to the selected instance.

## gRPC

1. For [federation lookups](/development-pepeunit/mechanics/api#federation-lookups), the app sends a REST request to its own instance.
2. Instances communicate through the `pepeunit.federation.v1.Federation` service over HTTP/2.

The contract is in `pepeunit_server/src/interface_adapters/federation/federation.proto`. For incoming connections, [configure Nginx](/deployment/nginx#nginx-reverse-proxy) to forward `/pepeunit.federation.v1.Federation/`.

| Method | Exchange |
| --- | --- |
| `OpenGlobalInstance` | An instance with a public HTTPS address sends its URL, a challenge, protocol versions and its public key or fingerprint. The peer signs its response. |
| `OpenLocalInstance` | An instance without a public address calls the gateway twice. It receives a signed response and a fresh challenge, then signs the challenge to prove key ownership. |
| `Exchange` | Trusted peers open a bidirectional stream. The initiator sends a short-lived, single-use instance JWT and receives a signed acknowledgement. The stream carries requests, replies, updates and messages for links. |

## Peer

A `Peer` stores a neighbor’s address, trust status, most recent poll result, and instance details.

| Status | Meaning |
| --- | --- |
| `New` | The address is known. Key exchange is pending |
| `Pending` | The instance has received the key. Its owner needs to check the fingerprint |
| `Trust` | The instances can exchange data |
| `Blocked` | The neighbor is blocked |

## What each instance exposes

Use your favorite instance’s user token for these [REST requests](/development-pepeunit/mechanics/api#requests). That instance supplies the peer list, so you can view it without signing in to each peer.

| Path under `/api/v1` | Response |
| --- | --- |
| `/instance` | Instance version, state, flags, settings, counts, contacts, and avatar |
| `/peers` | Known peers and their state |
| `/peers/addresses` | Known instance addresses |
| `/peers/repositories` | Public Repo URLs and hosting platforms |
| `/federation/summary` | User, Unit and IO totals across the local instance and trusted peers. Repository and active link counts for the local instance only |

### Rates and daily bonus

From 1.8, the instance profile includes `pu_ff_registration_enable` for registration and `pu_ff_billing_enable` for billing. When billing is enabled, peers publish three values in wei under `settings`.

| Field | What to compare |
| --- | --- |
| `billing_message_price_wei` | Cost of 3,600 weighted messages in the last closed hour |
| `billing_storage_price_wei` | Cost of one GB of storage for that hour |
| `billing_daily_bonus_wei` | Current daily bonus top-up level |

Values are decimal strings. A missing rate means the price is unknown. A zero daily bonus means there is no automatic top-up. This publication excludes users’ spending limits, wallet addresses and balances. Each instance [meters its side of a cross-instance delivery](/development-pepeunit/mechanics/billing#unitio-messages).

## How an instance polls peers

Trusted instances send each other updates on a schedule. The server can also request data from a peer. The app reads the latest saved data from `/peers`.

## What an Admin can do

| Action | Method | Minimum role |
| --- | --- | --- |
| Add an address | `POST /peers` | `Admin` |
| Poll one peer | `POST /peers/{uuid}/scan` | `Admin` |
| Poll all peers, at most once every 10 minutes | `POST /peers/scan` | `Admin` |
| Change trust | `PATCH /peers/{uuid}` | `Owner` |
| Remove a peer | `DELETE /peers/{uuid}` | `Owner` |

The owner can also perform admin actions. A [notification](/development-pepeunit/mechanics/operations) reports the result of a bulk scan.

## What the client does

- Adding an address in [instance search](/user/network) saves it only on your device.
- When you choose a favorite, the app opens a separate session on that instance.
- To add a peer on the server, open `Moderation`.

## Exchange messages

The three RPCs are defined in `federation.proto`. Other names refer to commands carried by `Exchange`.

- `request_id` matches a response to its request.
- `route` describes the route.
- `signature` carries the signature for verification.
- `payload` contains exactly one message variant.

| Command | When it is used |
| --- | --- |
| `GetInstance` | Read instance details, version, and clock information |
| `ListPeers`, `ListRepositories` | Read pages of addresses and public repositories. Increment `offset` by the actual number of rows received |
| `SearchUsers`, `SearchUnits`, `ListUnitIO` | Find a user, a Unit, or its inputs and outputs when selecting the other endpoint |
| `NegotiateUnitIOLink` | Exchange a signed proposal and acceptance |
| `VerifyPeer` | Verify peer information |

A direct session lives in process memory. The `Peer` record, trust decision, and stored details survive a restart. A known peer can therefore appear temporarily disconnected.

### Negotiating an external link

The client searches for a remote Unit and its topics through the current instance. Only a session on the current instance is needed. The proposer selects their output or input, reviews `payload` and signs it. The other owner accepts on their instance. Trusted instances without a direct connection can communicate through a gateway.

The `stage` field in `NegotiateUnitIOLink` determines which fields the message carries. Each proposal has a matching acceptance stage.

| Proposer | Proposal | Acceptance |
| --- | --- | --- |
| Output owner | `Proposal` with `output_declaration` and `contract` | `Contract` with `proposal_uuid`, `input_signature` and `input_public_key` |
| Input owner | `InputProposal` with `input_declaration` and `contract` | `OutputContract` with `proposal_uuid`, `output_signature`, `output_public_key` and `output_declaration` |

For `InputProposal`, the `contract.payload` string includes `"initiator":"Input"`. The output owner’s server checks the input declaration against its own output. On acceptance it returns the output declaration for the input side to verify. `Proposal` keeps the original `payload` format without `initiator`.

The servers verify the source, owner key fingerprints, signatures over the same `payload` string and the selected topics. Acceptance refers to an existing `proposal_uuid`. Redelivering an acceptance cannot restore a deleted link. Data always flows from `Output` to `Input`.

## Troubleshooting

1. Check whether each server is `Global` or `Local`. For a public address, verify HTTPS and HTTP/2 at the outer and inner proxy. A local instance initiates the connection to its gateway.
2. If Swagger loads but exchange fails, separately check the gRPC path, `grpc_pass`, the clocks on both servers, and supported protocol versions.
3. On a key mismatch, check which `identity.pem` is mounted after an upgrade or restore. Verify the fingerprint with the owner over a known channel.
4. If exchange succeeds but data is missing, check `Trust`, the federation flag, and the `Active` status of the [link](/user/links). RPC timeout and UnitIO message lifetime have [separate settings](/deployment/instance-settings).
5. For an active link, check the creator’s spendable balance on each side. A paused remote input can return `MqttPublishFailed`. Calibration also temporarily suspends normal message processing.
