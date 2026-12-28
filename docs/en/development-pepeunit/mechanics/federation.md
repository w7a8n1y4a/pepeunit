# Instance federation

In 1.7, instances exchange profiles, addresses, and lists of public repositories over gRPC. The `pu_ff_federation_enable` flag in [instance settings](/deployment/instance-settings#flags) controls this exchange. The app reads data over REST after signing in to the selected instance.

## gRPC

For [federation lookups](/development-pepeunit/mechanics/api#federation-lookups), the app sends a REST request to its own instance. Instances communicate through the `pepeunit.federation.v1.Federation` service over HTTP/2. The contract is in `pepeunit_server/src/interface_adapters/federation/federation.proto`. For incoming connections, [configure Nginx](/deployment/nginx#nginx-reverse-proxy) to forward `/pepeunit.federation.v1.Federation/`.

| Method | Exchange |
| --- | --- |
| `OpenGlobalInstance` | An instance with a public HTTPS address sends its URL, a challenge, protocol versions and its public key or fingerprint. The peer signs its response. |
| `OpenLocalInstance` | An instance without a public address calls the gateway twice. It receives a signed response and a fresh challenge, then signs the challenge to prove key ownership. |
| `Exchange` | Trusted peers open a bidirectional stream. The initiator sends a short-lived, single-use instance JWT and receives a signed acknowledgement. The stream carries requests, replies, updates and messages for links. |

## Peer

A `Peer` records a neighboring instance’s address, trust status, latest poll result, and saved profile. A new address starts as `New`. After the key exchange, `Pending` means the owner needs to verify the key fingerprint. `Trust` allows data exchange and `Blocked` blocks the peer.

## What each instance exposes

Use your favorite instance’s user token for these [REST requests](/development-pepeunit/mechanics/api#requests). That instance supplies the peer list, so you can view it without signing in to each peer.

| Path under `/api/v1` | Response |
| --- | --- |
| `/instance` | Instance version, state, flags, settings, counts, contacts, and avatar |
| `/peers` | Known peers and their state |
| `/peers/addresses` | Known instance addresses |
| `/peers/repositories` | Public Repo URLs and hosting platforms |
| `/federation/summary` | User, Unit and IO totals across the local instance and trusted peers. Repository and active link counts for the local instance only |

## How an instance polls peers

Trusted instances send each other updates on a schedule. The server can also request data from a peer. The app reads the latest saved data from `/peers`.

## What an Admin can do

An `Admin` or `Owner` can add an address with `POST /peers` and start polls with `POST /peers/{uuid}/scan` or `POST /peers/scan`. A poll of all peers can start once every 10 minutes. A [notification](/development-pepeunit/mechanics/operations) reports the result. Only the `Owner` can change trust through `PATCH /peers/{uuid}` or remove a peer.

## What the client does

Adding an address in [instance search](/user/network) saves it only on your device. When you choose a favorite, the app opens a separate session on that instance. To add a peer on the server, open `Moderation`.
