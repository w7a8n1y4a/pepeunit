# Federation

After you [create or load your key](/user/start#account), open `Federation` to search for instances by address.

Until you choose a favorite, the app contacts only those instances where you already have an open session.

If the instance is missing, select `Add instance` and enter its address, for example `https://instance.example`. The app saves the address on your device without contacting the instance or registering an account.

## Favorite instance

The favorite instance is the one the app works with. It holds your account, `Unit`, `Repo`, and `Dashboard`.

A web deployment can set the initial address with `INSTANCE_URL`. The card shows the server version. This client works with 1.6.x, 1.7.x and 1.8.x.

The button above your account in the menu shows the favorite instance's address and opens its card. If you haven't chosen one yet, `Choose instance` opens the search.

1. Open `Federation` and search by address. The card shows the version and trust status when available
2. Select the instance's row to open its card. The favorite instance's domain is green
3. Select `Make favorite`. The client signs in to the instance and loads its details. First-time sign-in with a new key requires open registration. If it is closed, use the key of an existing account

`Make favorite` and `Remove from favorites` appear next to the instance name. Use the latter to clear the instance choice.

Switching favorites changes which Units, repositories and alerts you see. The client keeps a separate session for each address.

To sign in to a federation member, open its row, choose `Open by address` and then `Make favorite`. A local instance without a public address has no such button.

Saving an address, choosing a favorite and establishing trust between servers are separate actions.

- An address and a key suffice for ordinary sign-in.
- [External links](/user/links#external-link) require mutual trust. Sign in on your Unit’s instance to propose a link from your input or output. You can choose the remote topic through federation even when the peer has no public address.

## Instance card

After signing in, the client loads details about your favorite instance and its [peers](/development-pepeunit/mechanics/federation).

You can filter peers by trust status in search. Only instance admins and owners can use the `Blocked` filter.

| Section or action | Purpose |
| --- | --- |
| `Overview` | Repositories, units, connection percentage, users, feature flags, and seven days of hourly load history. The version and role appear below the avatar |
| `Open instance` | Opens the instance website |
| `Copy address` | Copies the instance address for adding it elsewhere |
| `Telegram Bot` | The favorite instance’s header button for linking [notifications](/user/alerts#settings) |
| `Instance users` | Searchable rows with avatars, roles and account status |
| `Commands` | Operations available to administrators and owners |
| `Dashboard` | Admins and the owner can check server health. The owner also has access to logs and limits |
| `Moderation` | The favorite instance’s server-side peer list. Available to [Admin](/development-pepeunit/mechanics/roles#admin) and `Owner` |
| `Announcements` | The owner can send a message to all active users |
| `Settings` | Configuration groups available to the [Owner](/development-pepeunit/mechanics/roles#owner) |
| `Monetization` | The owner manages billing and resource limits. Admins and the owner can view transaction history and calibration reports |

## Searching the network

In 1.7 and 1.8 the summary separates the current instance's statistics from the totals for the network of trusted instances.

Enter part of an instance address, name or key hash. Any part of the hash works, even a few characters from the middle. You can also paste a short fingerprint from a notification, such as `1234567…abcdef0`. Letter case does not matter. If a saved address disappears after filtering, reset the status to `All`.

### Sorting

The list starts with your favorite, followed by trusted, new, pending and, if visible to you, blocked instances. Each group starts with the highest user count.

- Select `Users` to sort the entire list by that count and select it again to reverse the order.
- `Trust` restores the groups.

### Peer card

Open a peer's row. In `Overview`, check its `Global` or `Local` type, version, key fingerprint, last exchange and available relays.

- A peer without a direct connection may still exchange data through a relay.
- Several entries can share one address. Check the fingerprint.

When federation is enabled, trusted peers offer `Users` and `Units` tabs.

- Search for a user by username, UUID or part of their public key hash. The peer handles the search. If it has not been updated to support partial hashes, paste the full hash. Select a user to list their Units.
- Search for a Unit by name, UUID or link and narrow the results by repository URL. Use the topic UUID search if you know a topic.

The Unit owner retains access to detailed values and secrets.

## Instance federation

Open the favorite instance card and choose `Moderation` in its left menu. The list shows peer domains, avatars, and statuses.

It opens with all statuses selected. Trusted peers are green, waiting peers yellow, and blocked peers red.

### Adding a peer and verifying trust

In 1.7 and 1.8, `Add instance` under `Moderation` adds a peer on the server with the status `New`. After the key exchange, the status changes to `Waiting`.

Before confirming trust, the owner verifies the key fingerprint with the other instance’s owner. [How polling works](/development-pepeunit/mechanics/federation#how-an-instance-polls-peers).

1. An administrator or owner opens the peer card and selects `Poll`.
2. If polling continues in the background, return to the card later and select `Refresh`. The result also appears in notifications.
3. When a pending peer has a key fingerprint, the owner of your instance can select `Trust`.
4. Obtain the SHA-256 fingerprint from the other owner over an independent channel, enter it and confirm. For mutual exchange, the other owner performs the same check.

### Key changes and revoking trust

- If an alert reports a changed key, contact the other owner to find out why.
- `Revoke trust` moves the peer back to pending.
- To block a peer, select a reason. After unblocking, confirm trust again.
- Deleting a peer can remove dependent external links.

Instances running 1.6 use the earlier peer list. Searching for Units through trusted instances and signing external links became available in 1.7.

## Users

In `Instance users`, enter a username or part of a public key hash. You can also paste a short fingerprint from a user card, such as `123456-abcdef`. The list shows each user's role and status. While billing is on, the owner also sees each user's `bonus + main` balance. On narrow screens the amounts appear below the username. Hover over the balance for exact values.

- The `Owner` can use `Grant admin` or `Revoke admin` to change the `Admin` role.
- An `Admin` or the `Owner` can select `Block` or `Unblock`.
- When billing is enabled, the owner can open any user card, including their own. Enter a positive amount, select `Grant bonus` or `Deduct bonus`, check the user ID and amount, then confirm. Deducting more than the available bonus takes the bonus balance below zero. The main balance and daily limit stay unchanged.

See [Roles](/development-pepeunit/mechanics/roles).

## Instance management

Open the favorite instance and choose a section on the left. On a phone, use the section list above the content.

- Owners can update the avatar in the overview. Click the picture or drop a square PNG, JPEG or WebP image onto it. The same limits apply as for the [account avatar](/user/account).
- Open `Settings` in the left menu and choose a category above its fields. See [Instance settings](/deployment/instance-settings).

### Limits and billing

Select a federation column header to sort instances. Select it again to reverse the order. On narrow screens, choose a field from the menu above the instances and use the arrow to reverse the order.

On a phone, tap the domain to open an instance. The arrow on the right of each card reveals the full domain, rates and feature status. Tap `Rates` above the list to switch all cards between counts and prices. Sorting by price or daily bonus also shows rates.

A check mark on an avatar means the instance is reachable. A cross indicates a connection error. The three icons represent users, repositories and units. The currency appears in the column header or next to the amount.

| Column | Meaning |
| --- | --- |
| `3,600 messages` | Price of 3,600 local messages. A cross-instance message counts twice |
| `1 GB for 1 hour` | Price of storing 1,000,000,000 bytes at the end of the hour |
| `Daily bonus` | Amount the server tops up the bonus balance to at 00:00 UTC. Higher balances stay intact |

Rates reflect the last completed billing hour and depend on load. `Free` means billing is off. A clock marks rates awaiting publication. A dash means the data is unavailable. The bonus column is hidden when none of the listed instances publishes a bonus. The rate columns are also hidden when all instances have billing off.

Select Gwei or ETH in account settings. The ≈ symbol marks rounded amounts. Hover over a rate or press and hold it to see the exact published amount in ETH. Try your own usage in the [account calculator](/user/account#cost-calculator).

If the instance supports billing, open `Monetization` on the instance card. On a phone, use the second list to select a tab. Use the refresh button next to the star to update the selected tab.

- **Billing**. The owner sets the price and daily bonus. Compare saved and proposed rates in the calculator before saving. The estimate assumes constant load and excludes personal limits.
- **Wallet**. The owner sets the [instance address](/user/ethereum-wallet#instance-address) for ETH deposits and configures RPC nodes. Copy or edit the address here. Select the eye icon to reveal the list of nodes.
- **Instance resources**. Set database and network limits, then return to `Billing` to preview costs with those limits. Select `Save` next to each field you want to apply. Other edits stay in the draft.
- **Calibration**. Admins and the owner can view reports when DataPipe is enabled. The owner can run a test with saved limits. Use [Announcements](/user/alerts#notifying-users) to warn users that ordinary UnitIO processing will pause during the test.
- **History**. Admins and the owner can review charges, Ethereum deposits and bonus adjustments. Expenses include only actual charges. Deposits include transfers from addresses without a matching account.

To check a deposit, search by user, wallet address or transaction hash and sort by amount as needed. Group by user to bring together transfers from past and current addresses. Group by wallet to review transfers from a single address.

See [instance settings](/deployment/instance-settings) and [billing formulas](/development-pepeunit/mechanics/billing).

### Monitoring

- Administrators and owners can open `Dashboard`.
- Owners can also review resource history for 1, 6 or 24 hours, individual measurements and estimated monthly traffic.
- Open `Limits` to review disk and network usage and go to limit settings.

See [Monitoring](/deployment/monitoring).

### Commands

- Under `Commands`, administrators and owners can poll peers and update repositories.
- Owners also see buttons to run [API E2E](/development-pepeunit/tests/integration-test), update all Units in automatic mode, and reboot the instance.

Check [Alerts](/user/alerts) for the results of [background operations](/development-pepeunit/mechanics/operations).
