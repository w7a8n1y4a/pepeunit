# Account

`Account` stores one key. You can use that key on different Pepeunit instances. The client opens a session on the [favorite instance](/user/network#favorite-instance) and registers the account there if the key is new to that instance. [How sign-in works](/development-pepeunit/mechanics/authentication).

| Action | Result |
| --- | --- |
| `Registration` → `Generate key` | Creates an `ML-DSA-87` key pair on the device. Further generation is available two minutes after starting |
| `Login` → `Load key` | Loads a saved key from a selected or dropped file |
| `Download key` | Saves the key to a file |
| `Sign out` | Clears the local key and ends the session in the app |

The client saves your key in the platform’s secure storage. If secure storage is unavailable, you can use a new key in the current session. After restarting the app, load it from your key file.

:::danger
Keep a private key backup apart from the device. You need the key to sign in. Access to the key file gives access to the account.
:::

## Profile

At sign-in, the client loads your [profile](#profile-sync) from your favorite instance in the background. Open `Account` and choose a tab from the sidebar or the drop-down list on a phone. The header includes `Download key` and `Sign out`.

### Overview

This tab shows your login and account ID. Select `Copy hash` to copy the full SHA-256 fingerprint of your public key to the clipboard (64 hexadecimal characters).

`My data` shows counts of your units, active links, repositories, and dashboards on your favorite instance. Select `Refresh statistics` to update the counts. All counts show zero when you have no favorite instance. A dash means the count is unavailable.

To change your avatar, select it or drop a 192 × 192 pixel PNG onto it. On a wide screen, the avatar is on the left. On a phone, open the `Overview` tab.

### Monitoring

`My units` shows available updates, update errors, and offline units. If your units report memory usage, the summary shows how many of them have 10% or less RAM or flash storage free. The charts under `Entire instance` show the overall load on your favorite instance.

### Settings

Enter a login and select `Save`. Logins can contain 4 to 20 Latin letters, digits, periods, hyphens, or underscores. [Send your profile](#profile-sync) to the instance so others can find you by your new login.

### Notifications

Choose whether to receive daily summaries, DataPipe alerts, and copies in Telegram. Set the delivery time for daily summaries in UTC. See [notification settings](/user/alerts#settings).

### Application

Choose the interface language and the time zone used for timestamps. On desktop, you can also set a keyboard shortcut to open the unit list.

### Profile sync

Check the address of your favorite instance. Save or reset any login changes before syncing.

- `Send` saves your login, avatar, and notification preferences on the instance. You can send the profile again after one minute.
- `Load` applies the profile from the instance to this device. This also happens automatically at sign-in.

On version 1.7, the profile also includes the interface language and UTC offset. If the instance has yet to save these preferences or runs version 1.6, loading the profile keeps your device’s current values. The language of the bundled documentation (`RU` / `EN`) and keyboard shortcuts stay local.

### Account transfer

On version 1.7, you can transfer your data in an encrypted archive of up to 10 MiB.

1. On the source instance, select `Export archive`. The archive key arrives in a private notification. Export requires notifications to be enabled on the instance.
2. Set the destination instance as your [favorite](/user/network#favorite-instance) and open `Account` → `Account transfer`.
3. Select `Choose archive`, pick the `.cms` file, enter the key from the notification, and select `Import account`. Check your notifications for the result.

See [what the archive includes and how to switch units](/roadmap/federation#account-migration).
