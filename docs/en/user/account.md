# Account

First, [create or load a key](/user/start#account) on your device. One key works on multiple Pepeunit instances.

When you select a [favorite instance](/user/network#favorite-instance), the client opens a separate session there. If the instance has never seen your public key, the client registers an account with it.

[How sign-in works](/development-pepeunit/mechanics/authentication).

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

## Distinguishing keys and hashes

| Item | Purpose |
| --- | --- |
| `pepeunit-ml-dsa-87.key` file | Sign in to your account, including on another device |
| Profile hash | Verify account identity |
| Key from an export notification | Decrypt one archive |

The hash and archive key each consist of 64 hexadecimal characters. Neither can sign you in.

- If the client reports an empty file or an invalid ML-DSA-87 private key, check which file you chose.
- If another device still opens your profile, download the key again **before signing out**.
- Signing out leaves the selected instance address and your server account data in place.

## Profile

At sign-in, the client loads your [profile](#profile-sync) from your favorite instance in the background.

Open `Account` and choose a tab from the sidebar or the drop-down list on a phone. The `Sign out` button is in the header.

### Overview

- In the section with your login and public key hash, select the green `Download key` button to save your private key for future sign-ins. Keep the file in a safe place.

- To share your account ID, select `Copy hash`. This copies the full SHA-256 fingerprint of your public key to the clipboard (64 hexadecimal characters).

#### Statistics

`My data` shows counts of your units, active links, repositories, and dashboards on your favorite instance. Select `Refresh statistics` to update the counts.

- All counts show zero when you have no favorite instance.
- A dash means the count is unavailable.

#### Avatar

On a wide screen, the avatar is on the left. On a phone, open the `Overview` tab. Select the avatar or drop a square PNG, JPEG or WebP image onto it.

| Image | Limits |
| --- | --- |
| Source file | Square PNG, JPEG or WebP, up to 16 MiB and 4096 × 4096 pixels |
| Saved avatar | 192 × 192 PNG, up to 128 KiB |

The app scales the entire image without cropping.

### Settings

Select `Save` at the bottom of the tab to save your login, notification preferences, language, and time zone on this device and send them to your favorite instance.

Changes to notification preferences, language, and time zone take effect on this device immediately.

- If you have no favorite instance, your settings stay on this device. Select `Save` again after choosing an instance or if sending fails.
- On version 1.6, this button sends only your login and notification preferences.

#### Login

Enter 4 to 20 Latin letters, digits, periods, hyphens, or underscores. Once the instance saves your new login, other users can find you by that name.

- To remove your login on a version 1.7 instance, clear the field and select `Save`.
- Select `Reset` to discard your edits and restore the previous login.

#### Notifications

Choose whether to receive daily summaries, DataPipe alerts, and copies in Telegram. Set the delivery time for daily summaries in UTC. See [notification settings](/user/alerts#settings).

#### Application

- Set `Balance display` to Gwei (the default) or ETH. This device remembers the unit for balances, prices and calculators across instances. Select the unit next to a field to convert just that input.
- Choose the interface language and the time zone used for timestamps. The bundled documentation opens in the interface language.
- On desktop, you can also set a keyboard shortcut to open the unit list.

On version 1.7, select `Save` to receive new [notifications and Telegram messages](/user/alerts#message-language) in the selected language. The server uses English until you save a language on the instance.

The time zone is a UTC offset. Change it manually when daylight saving time starts or ends.

:::tip
For example, to receive a summary at 09:00 at UTC+03:00, set it to 06:00 UTC.
:::

Check the address above the form before saving a new message language.

### Balance

If billing has ever been enabled on your favorite instance, open `Account` → `Balance`. The green card shows how much you can spend until midnight UTC, taking your remaining daily limit and `Bonus only` setting into account. Teal represents your bonus and purple represents your main balance.

Under `Spending`, select 24 hours, 7 days or 30 days. The chart ends at the latest recorded hour. Select a bar to see how much came from each balance for that UTC hour or day. Expand a transaction to see its details and exact amount in the selected unit.

The `Cost calculator` uses the last completed hour’s rates. Add incoming and outgoing messages separately for local and cross-instance traffic. For example, 100 local messages and 20 messages between instances count as 140 weighted messages. Enter the total data still on disk at the end of the hour in MiB.

The daily estimate assumes 24 identical hours. The amount beyond the daily bonus shows the share of the cost the bonus would leave uncovered. Actual charges depend on load, limits and available funds. Changing the example leaves your balance untouched.

#### Ethereum wallet

The profile overview shows the full address linked to the favorite instance below your public key hash. Open `Balance` to manage the wallet above your balance cards.

1. Select `Link wallet` or `Change wallet`. Enter the new address and request a message to sign.
2. Check the instance, account and wallet addresses. Sign the entire message with the new wallet using `personal_sign`, paste the signature and confirm. Never enter a private key.
3. After confirmation, select `Deposit` and copy the instance address. Send ETH on Ethereum Mainnet from the linked address. USDT transfers are not credited.

An account has one active address per instance. Your balance and history stay with the account when you change it. The binding at the Ethereum block timestamp determines who receives credit. Wait for a pending transfer to be included in a block before changing wallets.

### Profile sync

Use this tab to send or load your entire profile, including your avatar. Check the address of your favorite instance at the top of the tab.

- `Send` saves your login, avatar, and notification preferences on the instance. The one-minute wait between sends applies only to this button. You can still use `Save` in Settings during that time.
- `Load` applies the profile from the instance to this device. This also happens automatically at sign-in.

On version 1.7, the profile also includes the interface language and UTC offset. If the instance has yet to save these preferences or runs version 1.6, loading the profile keeps your device’s current values.

Keyboard shortcuts stay on this device.

- After switching instances, save or reset any login edits, then choose `Load` to use that instance's profile.
- Choose `Send` to apply the settings on this device to the selected instance.
- If the operation succeeds only partly, the client identifies the affected fields. Check them before retrying.

### Account transfer

On version 1.7, you can transfer your data in an encrypted archive of up to 10 MiB. The selected instance address appears at the top of the tab.

#### Before the transfer

Choose a destination you trust.

- Import updates the recipient's profile and settings and adds Units, their environments and state, inputs, outputs, internal links between the transferred Units and dashboards.
- The archive may contain private repository credentials.
- DataPipe configuration, measurement history and logs stay on the source instance. [Export the data you need](/user/datapipe/import) first.

#### Getting the archive and key

1. Check the source instance address and select `Export archive`.
2. Open the private account export notification (`ExportAccount: Success` in English) and select `Copy key`. This copies only the 64 characters in the result row, even if the notification is in Russian.

#### Import on the new instance

1. Set the destination instance as your [favorite](/user/network#favorite-instance) and open `Account` → `Account transfer`.
2. Check the destination instance address. Select `Choose archive` and pick the `.cms` file.
3. Paste the key into the form and select `Import account`.

- A successful import notification lists the numbers of items restored.
- If repository checks fail, the result identifies the affected repositories and explains each failure. Fix the issues and try the import again.

:::warning
Use the key for the specific archive you selected. The instance generates a fresh key for each export.

If [Telegram copies](/user/alerts#telegram) are enabled, the key also appears in the bot conversation. Keep it separate from the `.cms` file.
:::

#### Checking the result

Wait for the import notification.

- On failure, check access to each listed repository and verify the tag, manifest and release asset.
- After a successful import, check your new Units and dashboards. [Switch each device to the new instance](/user/unit/create-physic-unit#move-to-another-instance), configure DataPipe and agree on new [external links](/user/links).
