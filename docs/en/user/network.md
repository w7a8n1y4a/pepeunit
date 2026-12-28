# Federation

After you [create or load a key](/user/start#account), open `Federation` to search for instances by address. Until you choose a favorite, the app contacts only those instances where you already have an open session.

If the instance is missing, select `Add instance` and enter its address, for example `https://instance.example`. The app saves the address on your device without contacting the instance or registering an account.

## Favorite instance

The favorite instance is the one the app works with. It holds your account, `Unit`, `Repo`, and `Dashboard`. A web deployment can set the initial address with `INSTANCE_URL`. The card shows the server version. This client works with 1.6.x and 1.7.x.

The button above your account in the menu shows the favorite instance's address and opens its card. If you haven't chosen one yet, `Choose instance` opens the search.

1. Open `Federation` and search by address. The card shows the version and trust status when available
1. Select the instance's row to open its card. The favorite instance's domain is green
1. Select `Make favorite`. The client signs in to the instance and loads its details. If you have no account there, the client registers one with your public key

`Make favorite` and `Remove from favorites` appear next to the instance name. Use the latter to clear the instance choice.

## Instance card

After signing in, the client loads details about your favorite instance and its [peers](/development-pepeunit/mechanics/federation). You can filter peers by trust status in search. Only instance admins and owners can use the `Blocked` filter.

Section or action | Purpose
-- | --
`Overview` | Repositories, units, connection percentage, users, feature flags, and seven days of hourly load history. The version and role appear below the avatar
`Open instance` | Opens the instance website
`Copy address` | Copies the instance address for adding it elsewhere
`Telegram Bot` | The favorite instance’s header button for linking [notifications](/user/alerts#settings)
`Instance users` | Searchable rows with avatars, roles and account status
`Settings` | Configuration groups available to the [Owner](/development-pepeunit/mechanics/roles#owner)
`Commands` | Operations available to administrators and owners
`Moderation` | The favorite instance’s server-side peer list. Available to [Admin](/development-pepeunit/mechanics/roles#admin) and `Owner`

## Instance federation

Open the favorite instance card and choose `Moderation` in its left menu. The list shows peer domains, avatars, and statuses. It opens with all statuses selected. Trusted peers are green, waiting peers yellow, and blocked peers red.

In 1.7, `Add instance` under `Moderation` adds a peer on the server with the status `New`. After the key exchange, the status changes to `Waiting`. Before confirming trust, the owner verifies the key fingerprint with the other instance’s owner. [How polling works](/development-pepeunit/mechanics/federation#how-an-instance-polls-peers).

## Users

`Instance users` opens login search and user cards with their roles and statuses. The instance portrait and menu stay on the left on wide screens.

- `Owner` assigns and removes the `Admin` role: `Grant admin`, `Revoke admin`
- `Admin` and `Owner` block and unblock: `Block`, `Unblock`

See [Roles](/development-pepeunit/mechanics/roles).

## Instance management

Open the favorite instance and choose a section on the left. On a phone, use the section list above the content.

- Owners can update the avatar in the overview. Click the picture or drop a square PNG, JPEG or WebP image onto it. The same limits apply as for the [account avatar](/user/account).
- Open `Settings` in the left menu and choose a category above its fields. See [Instance settings](/deployment/instance-settings).
- `Resources` shows usage for the last 1, 6, or 24 hours, estimated monthly traffic, and the share of the limit used. The measurements table and monthly traffic estimate are shown in this section. Use `Limits` to configure disk and network limits. [Monitoring](/deployment/monitoring).
- `Commands`: `Tests`, `Poll neighbors`, `Update repositories`, `Update all units`, `Reboot`. The result arrives as a [notification](/user/alerts), and what each command does: [Operations and notifications](/development-pepeunit/mechanics/operations)
