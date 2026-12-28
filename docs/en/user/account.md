# Account

`Account` stores one key. You can use that key on different Pepeunit instances. The client opens a session on the [favorite instance](/user/network#favorite-instance) and registers the account there if the key is new to that instance. [How sign-in works](/development-pepeunit/mechanics/authentication).

| Action | Result |
| --- | --- |
| `Registration` → `Generate key` | Creates an `ML-DSA-87` key pair on the device. Further generation is available two minutes after starting |
| `Login` → `Load key` | Loads a saved key from a selected or dropped file |
| `Overview` → `Download key` | Saves the account’s private key to a file |
| `Sign out` | Clears the local key and ends the session in the app |

The client saves your key in the platform’s secure storage. If secure storage is unavailable, you can use a new key in the current session. After restarting the app, load it from your key file.

:::danger
Keep a private key backup apart from the device. You need the key to sign in. Access to the key file gives access to the account.
:::

## Profile

At sign-in, the client loads your [profile](#profile-sync) from your favorite instance in the background. Open `Account` and choose a tab from the sidebar or the drop-down list on a phone. The `Sign out` button is in the header.

### Overview

In the section with your login and public key hash, select the green `Download key` button to save your private key for future sign-ins. Keep the file in a safe place.

To share your account ID, select `Copy hash`. This copies the full SHA-256 fingerprint of your public key to the clipboard (64 hexadecimal characters).

`My data` shows counts of your units, active links, repositories, and dashboards on your favorite instance. Select `Refresh statistics` to update the counts. All counts show zero when you have no favorite instance. A dash means the count is unavailable.

On a wide screen, the avatar is on the left. On a phone, open the `Overview` tab. Select the avatar or drop a square PNG, JPEG or WebP image onto it. The source file can be up to 16 MiB and 4096 × 4096 pixels. The app scales the entire image to a 192 × 192 PNG without cropping. The resulting avatar must fit within 128 KiB.

### Settings

#### Login

Enter a login and select `Save`. Logins can contain 4 to 20 Latin letters, digits, periods, hyphens, or underscores. [Send your profile](#profile-sync) to the instance so others can find you by your new login.

#### Notifications

Choose whether to receive daily summaries, DataPipe alerts, and copies in Telegram. Set the delivery time for daily summaries in UTC. See [notification settings](/user/alerts#settings).

#### Application

Choose the interface language and the time zone used for timestamps. The bundled documentation opens in the interface language. On desktop, you can also set a keyboard shortcut to open the unit list.

### Profile sync

Save or reset any login changes before syncing. Check the address of your favorite instance at the top of the tab, then choose one of the two cards below it.

- `Send` saves your login, avatar, and notification preferences on the instance. You can send the profile again after one minute.
- `Load` applies the profile from the instance to this device. This also happens automatically at sign-in.

On version 1.7, the profile also includes the interface language and UTC offset. If the instance has yet to save these preferences or runs version 1.6, loading the profile keeps your device’s current values. Keyboard shortcuts stay on this device.

### Account transfer

On version 1.7, you can transfer your data in an encrypted archive of up to 10 MiB. The selected instance address appears at the top of the tab.

1. Check the source instance address and select `Export archive`. Notifications must be enabled on the instance. Open the private `Account Export Key` notification and select `Copy key`. This copies only the 64 characters from the `Result` row.
2. Set the destination instance as your [favorite](/user/network#favorite-instance) and open `Account` → `Account transfer`.
3. Check the destination instance address. Select `Choose archive` and pick the `.cms` file.
4. Paste the key into the form and select `Import account`. A successful import notification lists the numbers of items restored. If repository checks fail, the `Result` rows identify the affected repositories and explain each failure. Fix the issues and try the import again.

See [what the archive includes and how to switch units](/roadmap/federation#account-migration).
