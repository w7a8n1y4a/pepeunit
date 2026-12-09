# Network

Use `Network` to find Pepeunit instances and open their cards. How instances learn about each other: [Federation](/development-pepeunit/mechanics/federation).

## Favorite instance

The favorite instance is the one the app works with. It holds your account, `Unit`, `Repo`, and `Dashboard`. A web deployment can set the initial address with `INSTANCE_URL`. The card shows the server version. This client works with 1.6.x.

The button above your account in the menu shows the favorite instance's address and opens its card. If you haven't chosen one yet, `Choose instance` opens the search.

1. Open `Network` and search by address. The card shows the version and trust status when available
1. Open the card of the instance you need
1. `Make favorite`. If you have no account on it, the client registers one with the same key

`Remove from favorites` clears the instance choice in the app.

## Instance card

Section or action | Purpose
-- | --
`Overview` | Status and counts of users, units, and repositories. The version and role appear below the avatar
`Copy address` | The button next to the full API address below the instance name
`Sign in again` | Refreshes the session in the instance management section
`Telegram Bot` | Opens the instance bot to link [notifications](/user/alerts#settings)
`Instance users` | Directory of users on the favorite instance
`Settings` | Configuration groups available to the [Owner](/development-pepeunit/mechanics/roles#owner)
`Commands` | Operations available to administrators and owners
`Moderation` | For a neighboring instance: `Trust`, `Block`, `Scan`, `Delete`. [Admin](/development-pepeunit/mechanics/roles#admin) and `Owner` only

## Your own instance lists

Open `Search settings` in `Network`. The lists expand above the results and are stored only in the app.

- `Allow list` shows only the listed instances when the list has entries
- `Deny list` hides the listed instances

Open a list and select an address to add or remove it. Select `Add instance` in the upper right to save an address the app doesn't know yet. Enter its origin or its full `/api/v1/instance` link.

## Users

`Instance users` in the card of the favorite instance: search by login and a user card with the role and status.

- `Owner` assigns and removes the `Admin` role: `Grant admin`, `Revoke admin`
- `Admin` and `Owner` block and unblock: `Block`, `Unblock`

See [Roles](/development-pepeunit/mechanics/roles).

## Instance management

Open the favorite instance and choose a section on the left. On a phone, use the section list above the content.

- Owners can update the avatar in the overview. Click the picture or drop a 192 × 192 PNG onto it.
- Edit values directly in the corresponding group under `Settings`. See [Instance settings](/deployment/instance-settings).
- `Resources` shows usage for the last 1, 6, or 24 hours, estimated monthly traffic, and the share of the limit used. The measurements table and monthly traffic estimate are shown in this section. Use `Limits` to configure disk and network limits. [Monitoring](/deployment/monitoring).
- `Commands`: `Tests`, `Poll neighbors`, `Update repositories`, `Update all units`, `Reboot`. The result arrives as a [notification](/user/alerts), and what each command does: [Operations and notifications](/development-pepeunit/mechanics/operations)
- `Add instance` in the commands section registers a neighbor by its `/api/v1/instance` address on the favorite instance
