# Account

First, [create or load a key](/user/start#account) on your device. One key works on multiple Pepeunit instances.

When you select a [favorite instance](/user/network#favorite-instance), the client opens a separate session there. If the instance has never seen your public key and registration is open, the client registers an account with it.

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

- When billing is configured on your favorite instance, the overview shows the bonus and main balances. If you linked an [Ethereum wallet](#ethereum-wallet), a separate card shows its full address and a copy button.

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

- To remove your login on an instance running 1.7 or 1.8, clear the field and select `Save`.
- Select `Reset` to discard your edits and restore the previous login.

#### Notifications

Choose whether to receive daily summaries, DataPipe alerts, and copies in Telegram. Set the delivery time for daily summaries in UTC. See [notification settings](/user/alerts#settings).

#### Application

- Set `Balance display` to Gwei (the default) or ETH. This device remembers the unit for balances, prices and calculators across instances. Select the unit next to a field to convert just that input.
- Choose the interface language and the time zone used for timestamps. The bundled documentation opens in the interface language.
- On desktop, you can also set a keyboard shortcut to open the unit list.

On versions 1.7 and 1.8, select `Save` to receive new [notifications and Telegram messages](/user/alerts#message-language) in the selected language. The server uses English until you save a language on the instance.

The time zone is a UTC offset. Change it manually when daylight saving time starts or ends.

:::tip
For example, to receive a summary at 09:00 at UTC+03:00, set it to 06:00 UTC.
:::

Check the address above the form before saving a new message language.

### Balance

Open `Account` → `Wallet` on your favorite instance. This tab appears when the owner first enables billing. If the owner later disables it, charges stop and you can still view your balances and history. Each instance has its own rates, balances and wallet binding.

The navigation menu shows rounded balances below your username as `bonus + main`. The client refreshes them every minute.

The wallet opens on `Balance`. Switch tabs using the buttons at the top or the dropdown on narrow screens.

| Metric | Meaning |
| --- | --- |
| `Available today` | The smaller of your remaining daily allowance and the funds you can spend |
| `Bonus balance` | Credits provided by the instance. The server spends these first |
| `Main balance` | Confirmed deposits minus debits from this balance. To spend these funds, turn off `Bonus only` |

Amounts default to Gwei. One Gwei equals 1,000,000,000 wei and one ETH equals 1,000,000,000 Gwei. The ≈ symbol marks rounded amounts. Changing units in [application settings](#application) leaves your balance unchanged.

#### Daily limit and bonus

When billing starts or you register on an instance with billing enabled, your initial daily limit equals the daily bonus. `Bonus only` is on by default. You can use the instance without linking a wallet as long as you have enough bonus funds and daily allowance.

At 00:00 UTC the server tops up your bonus balance **to** the configured amount. For example, with a daily bonus of 240 Gwei, a balance of 40 Gwei rises to 240 Gwei and a balance of 300 Gwei stays at 300 Gwei. The owner can add or deduct bonuses manually. If the bonus balance is negative, you have zero spendable bonuses. Your daily limit stays the same when the bonus changes.

1. Open `Limit` and enter a new `Limit for both balances · UTC`. The bar shows how much of that limit you have spent today. Your current limit stays in effect until you save.
2. To use deposits after your bonus runs out, turn off `Bonus only`. Check the limit, select `Save` and confirm.
3. Go back to `Balance` and check the amount under `Available today`. Suppose you have spent 200 Gwei of a 300 Gwei limit and have 40 Gwei in bonus funds left. With `Bonus only`, you can spend 40 Gwei. If you allow main balance spending and have enough funds, you can spend 100 Gwei.

The new limit and mode apply when the server settles outstanding hours. Deposits and settings changes preserve the amount already spent today. A new day starts at 00:00 UTC regardless of the device time zone.

The server automatically turns on `Bonus only` if the owner reduces the daily bonus, raises the base price or increases the price per unit of storage. This also happens if a new calibration produces a lower throughput measurement. Review the [instance terms](/user/network#limits-and-billing) before allowing main balance spending again.

#### If UnitIO processing pauses

Check the message above your balances. During a pause the server skips new messages on your topics. After processing resumes, check for fresh readings. Stored data still counts toward the storage calculation.

| Cause | What to do |
| --- | --- |
| Daily limit is zero | Set a limit above today’s spending |
| Daily limit exhausted | Raise the limit or wait for the next UTC day |
| Bonus used up | Wait for the daily top-up or allow main balance spending if you have funds |
| Both balances empty | Check the daily bonus and [deposit ETH](#ethereum-wallet) if needed. To spend deposits, turn off `Bonus only` |
| Calibration in progress | Wait until the test ends. The server pauses ordinary UnitIO processing for all users during calibration |

#### Cost calculator

Open `Calculator` and select `Refresh` to get updated balances and rates. The first estimate uses base rates at ×1. Once the instance publishes both rates, the estimate reflects the load during the last full hour. Enter usage for **one hour**.

- In `Local messages/h`, enter the sum of incoming and outgoing messages on your own instance.
- In `External messages/h ×2`, enter the sum of incoming and outgoing messages over external links. The client doubles the count for you. For example, 100 local and 20 external messages give 140 weighted messages.
- In `Storage, MiB`, enter the total size of saved UnitIO values and DataPipe samples at the end of the hour. If you had 100 MiB and deleted 20 MiB, enter 80. If the size stays the same during the next hour, that hour also includes 80 MiB.

Select `Cost breakdown` to see rates, the share spent on messaging and storage, and formulas. The daily estimate assumes 24 identical hours. `Beyond the daily bonus` compares that estimate with the full daily bonus. Editing the example leaves your balance untouched. Actual rates depend on load and can change every hour. See [formulas and debit order](/development-pepeunit/mechanics/billing).

#### Spending and transactions

Under `Chart`, select `24 h`, `7 days` or `30 days`. The chart ends at the latest recorded hour. Select a bar by touch, mouse or arrow keys to see each balance’s contribution for that UTC hour or day. If totals cover only the loaded hours, select `Load more`.

Open `History`, choose the transaction type, sort by date or amount and expand a row for details. You can search deposits by wallet address or transaction hash.

- `Debits` includes only hours with actual charges. Each entry shows weighted messages, storage, the limit at settlement and debits from both balances. `Before limits` shows the full hourly cost. `Debited` can be lower because of the daily limit or available funds. Any shortfall does not carry over as debt.
- `Deposits` shows credited ETH transfers, amounts, addresses, transaction hashes and block details. Deposits from previously linked wallets stay visible.
- `Bonuses` shows manual credits and deductions by the instance owner.

#### Ethereum wallet

[Create a wallet on Linux and sign a message](/user/ethereum-wallet) · [Go to signing](/user/ethereum-wallet#sign-the-message)

Open `Wallet` → `Manage`. At the top, you can copy your current Ethereum address and check when you linked it, even if billing is off. When billing is on, choose an action below the address to see the form and a link to the relevant guide.

Each account can have one active address per instance. An address can be linked to only one account at a time on that instance. The current address stays active until you confirm a change.

1. Select `Link wallet` or `Change wallet`. Enter the address you will send ETH from and select `Request message to sign`.
2. Check the instance domain, account, account key hash, addresses and network (`Chain ID: 1`). Copy the exact text and sign it with the **new wallet** using `personal_sign`. Linking requires only a message signature. Never share your private key or recovery phrase.
3. Paste the signature, select the link or change button and confirm. The message is single-use and expires after five minutes. Request a new message if it expires or verification fails.

Deposit funds while billing is enabled. The funds go to your account balance on the selected instance. The client does not support withdrawals or moving funds between instances.

**To add funds**, select `Deposit` and copy the `Instance deposit address`. Check it against the recipient in your wallet before sending. Send ETH directly on Ethereum Mainnet from the linked address. Token transfers including USDT, internal contract transfers and transfers on other networks do not qualify. Withdrawing from an exchange may use the exchange’s address as the sender.

The server polls Ethereum once a minute and credits a successful transfer after the block is finalized and at least two nodes agree on the data. Select `Refresh` and check `History` → `Deposits`. If the transfer is missing, check its status, network, addresses and block time. To avoid a duplicate deposit, find out what happened before sending another transfer.

Your balance and history stay with your account when you change wallets. The server checks who had the sending address linked **at the Ethereum block timestamp**. Wait for a pending transfer to appear in a block before switching wallets. If the address was unlinked at the block timestamp, linking it later will not credit that transfer retroactively.

### Profile sync

Use this tab to send or load your entire profile, including your avatar. Check the address of your favorite instance at the top of the tab.

- `Send` saves your login, avatar, and notification preferences on the instance. The one-minute wait between sends applies only to this button. You can still use `Save` in Settings during that time.
- `Load` applies the profile from the instance to this device. This also happens automatically at sign-in.

On versions 1.7 and 1.8, the profile also includes the interface language and UTC offset. If the instance has yet to save these preferences or runs version 1.6, loading the profile keeps your device’s current values.

Keyboard shortcuts and the Gwei or ETH preference stay on this device.

- After switching instances, save or reset any login edits, then choose `Load` to use that instance's profile.
- Choose `Send` to apply the settings on this device to the selected instance.
- If the operation succeeds only partly, the client identifies the affected fields. Check them before retrying.

### Account transfer

On versions 1.7 and 1.8, you can transfer your data in an encrypted archive of up to 10 MiB. The selected instance address appears at the top of the tab.

#### Before the transfer

Choose a destination you trust.

- Import updates the recipient's profile and settings and adds Units, their environments and state, inputs, outputs, internal links between the transferred Units and dashboards.
- Balances, debit and deposit history, spending limits, bonus preferences and the linked wallet stay on the source instance. Check the [balance](#balance) on the destination before starting your Units.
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
