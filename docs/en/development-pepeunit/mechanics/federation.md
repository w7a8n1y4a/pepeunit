# Instance federation

Instances exchange public profiles, addresses, and public Repo catalogs. Accounts register with each instance separately. UnitIO links and their data operate within an instance. `pu_ff_federation_enable` in [instance settings](/deployment/instance-settings#flags) controls server polling.

## Peer

A `Peer` stores the `/api/v1/instance` URL, trust status, the last polling result, and the saved profile. Its URL uses HTTP or HTTPS and the full profile path. `Trust` allows polling, `Pending` awaits an administrator decision, and `Blocking` excludes the peer from polling.

At startup, the server adds its own URL to `peers` with status `Trust` if the entry is absent.

## What each instance exposes

| Path under `/api/v1` | Response |
| --- | --- |
| `/instance` | Version, status, flags, public settings, links, and contacts |
| `/peers` | Known peers and their state |
| `/peers/addresses` | Known instance addresses |
| `/peers/repositories` | Public Repo URLs and hosting platforms |

## How an instance polls peers

The server reads the profile, addresses, and public repositories from trusted peers. At startup, it checks its own trusted URL if it has no successful poll yet. Scheduled polling starts hourly with a random delay of up to an hour. A successful poll records the state and latency. Discovered addresses are added as `Pending` and discovered public Repos enter the local catalog. `pu_instance_retention_days` controls when an unresponsive trusted peer is retried and removed.

## What an Admin can do

An `Admin` adds peers, changes trust to `Trust` or `Blocking`, starts polls, and removes peers. `POST /peers` creates a trusted peer, `PATCH /peers/{uuid}` changes trust, and `POST /peers/{uuid}/scan` and `POST /peers/scan` start polls. Fleet polling can start at most once every 10 minutes. A [notification](/development-pepeunit/mechanics/operations) reports the result.

## What the client does

The client stores the favorite instance, locally added addresses, and allowed and blocked addresses. These preferences affect [instance search](/user/network) and leave server-side trust settings independent.
