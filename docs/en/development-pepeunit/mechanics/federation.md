# Instance federation

In 1.7, instances exchange profiles, addresses, and lists of public repositories over gRPC. The `pu_ff_federation_enable` flag in [instance settings](/deployment/instance-settings#flags) controls this exchange. The app reads data over REST after signing in to the selected instance.

## Peer

A `Peer` records a neighboring instance’s address, trust status, latest poll result, and saved profile. A new address starts as `New`. After the key exchange, `Pending` means the owner needs to verify the key fingerprint. `Trust` allows data exchange and `Blocking` blocks the peer.

## What each instance exposes

Use your favorite instance’s user token for these [REST requests](/development-pepeunit/mechanics/api#requests). That instance supplies the peer list, so you can view it without signing in to each peer.

| Path under `/api/v1` | Response |
| --- | --- |
| `/instance` | Instance version, state, flags, settings, counts, contacts, and avatar |
| `/peers` | Known peers and their state |
| `/peers/addresses` | Known instance addresses |
| `/peers/repositories` | Public Repo URLs and hosting platforms |

## How an instance polls peers

Trusted instances send each other updates on a schedule. The server can also request data from a peer. The app reads the latest saved data from `/peers`.

## What an Admin can do

An `Admin` or `Owner` can add an address with `POST /peers` and start polls with `POST /peers/{uuid}/scan` or `POST /peers/scan`. A poll of all peers can start once every 10 minutes. A [notification](/development-pepeunit/mechanics/operations) reports the result. Only the `Owner` can change trust through `PATCH /peers/{uuid}` or remove a peer.

## What the client does

Adding an address in [instance search](/user/network) saves it only on your device. When you choose a favorite, the app opens a separate session on that instance. To add a peer on the server, open `Moderation`.
