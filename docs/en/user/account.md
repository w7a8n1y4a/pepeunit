# Account

First, [create or load a key](/user/start#account) on your device. One key works on multiple Pepeunit instances. When you select a [favorite instance](/user/network#favorite-instance), the client opens a separate session there. If the instance has never seen your public key, the client registers an account with it. [How sign-in works](/development-pepeunit/mechanics/authentication).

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

Select `Save` at the bottom of the tab to save your login, notification preferences, language, and time zone on this device and send them to your favorite instance. Changes to notification preferences, language, and time zone take effect on this device immediately.

If you have no favorite instance, your settings stay on this device. Select `Save` again after choosing an instance or if sending fails. On version 1.6, this button sends only your login and notification preferences.

#### Login

Enter 4 to 20 Latin letters, digits, periods, hyphens, or underscores. Once the instance saves your new login, other users can find you by that name.

To remove your login on a version 1.7 instance, clear the field and select `Save`. Select `Reset` to discard your edits and restore the previous login.

#### Notifications

Choose whether to receive daily summaries, DataPipe alerts, and copies in Telegram. Set the delivery time for daily summaries in UTC. See [notification settings](/user/alerts#settings).

#### Application

Choose the interface language and the time zone used for timestamps. The bundled documentation opens in the interface language. On desktop, you can also set a keyboard shortcut to open the unit list.

On version 1.7, select `Save` to receive new [notifications and Telegram messages](/user/alerts#message-language) in the selected language. The server uses English until you save a language on the instance.

### Profile sync

Use this tab to send or load your entire profile, including your avatar. Check the address of your favorite instance at the top of the tab.

- `Send` saves your login, avatar, and notification preferences on the instance. The one-minute wait between sends applies only to this button. You can still use `Save` in Settings during that time.
- `Load` applies the profile from the instance to this device. This also happens automatically at sign-in.

On version 1.7, the profile also includes the interface language and UTC offset. If the instance has yet to save these preferences or runs version 1.6, loading the profile keeps your device’s current values. Keyboard shortcuts stay on this device.

### Account transfer

On version 1.7, you can transfer your data in an encrypted archive of up to 10 MiB. The selected instance address appears at the top of the tab.

1. Check the source instance address and select `Export archive`. Open the private account export notification (`ExportAccount: Success` in English) and select `Copy key`. This copies only the 64 characters in the result row, even if the notification is in Russian.
2. Set the destination instance as your [favorite](/user/network#favorite-instance) and open `Account` → `Account transfer`.
3. Check the destination instance address. Select `Choose archive` and pick the `.cms` file.
4. Paste the key into the form and select `Import account`. A successful import notification lists the numbers of items restored. If repository checks fail, the result identifies the affected repositories and explains each failure. Fix the issues and try the import again.

If you linked Telegram and enabled [notification copies](/user/alerts#telegram), the bot also sends the key. In English the message reads `ExportAccount: Success: Key: <key>`. Keep the key separate from the archive.

See [what the archive includes and how to switch units](/roadmap/federation#account-migration).
