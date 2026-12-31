# Alerts

Open `Alerts` after signing in on your favorite instance. Each recipient has a separate inbox.

See [Operations and notifications](/development-pepeunit/mechanics/operations#notifications) for message types and recipients.

## List

New notifications appear automatically. Each row shows the type, time, and a short message. Select a notification to mark it as read and expand its details.

Text search, pagination, and `Read all` are above the list. Open `Filters` to choose read status or notification types. Available types depend on your role.

The time is shown in the time zone from `Account` → `Settings` → `Application`.

Long lines wrap to fit the screen. Copying a selection preserves the original text without adding line breaks.

### Finding a message you have read

The default view shows unread messages. Opening a message keeps it expanded even when its status changes.

- To find it again after closing it, choose `Filters` → `Status` → `All` or `Read`.
- `Read all` marks every message for this account on this instance as read, including hidden results and other pages.

### Search and actions

Search respects the selected status and types. Enter a Unit name, a message type such as `UpdateRepo` or part of the summary.

The client searches older pages as needed. For peer and repository sync alerts, search also matches addresses in the details table, even if they do not fit in the preview.

| What happened | What to check |
| --- | --- |
| Firmware update failed | Select `Open device` and check the tag, release asset and [logs](/user/unit/manage#control-unit) |
| You received a link proposal | Choose `Open links`, [verify the contract](/user/links#signatures-and-proposals) and decide whether to sign |
| An instance did not respond to a scan | Select `Open instance`. If the peer has no public address, the alert shows its fingerprint. You can paste it into the search field on the `Federation` page |
| A repository failed to sync | Expand the alert to see the repository URL and the reason for the failure. Select `Open repository` to view its details |
| New instance detected | Only the owner receives this notice. Open `Moderation` on your instance card. Find the peer by domain or part of its hash and verify the full fingerprint with its owner before deciding whether to trust it |
| A peer key changed | The owner can choose `Review instance`. Verify the new fingerprint with the peer owner |
| Account export completed | Select `Copy key`. The clipboard receives only the 64 characters needed for [import](/user/account#account-transfer) |
| Account import failed | Open the notification to see a table of repository names and failure reasons |
| `Owner announcement` (`OwnerAnnouncement`) | Check the instance domain and expand the full message. If the owner announces a price change, review your [balance and daily limit](/user/account#balance) |
| `Calibration` | The owner receives the test result. Open `Calibration` on the instance card for the detailed report |

When you scan all instances or sync all repositories, the report lists the total number of failures and up to ten affected instances or repositories.

### Notifying users

On 1.8, the owner can open `Announcements` on the instance card, enter up to 4,096 characters and review the preview. Select `Send to everyone` and confirm. All active users receive the message even if billing is off. For example, announce the calibration schedule or a pricing change. Check actual debits and deposits in [transactions](/user/account#spending-and-transactions).

## Settings

Open `Account` → `Settings` → `Notifications`.

Changes take effect immediately on this device. To send them to your favorite instance, select `Save` at the bottom of the [Settings tab](/user/account#settings).

| Setting | What it means |
| --- | --- |
| `Daily summaries` | Receive summaries of errors over the last 24 hours |
| `UTC time` | When to send the summaries. Select hours and minutes separately |
| `DataPipe` | Receive `DataPipeAlert` when an [alerts](/user/datapipe/datapipe#alerts) rule fires. The rule on the topic stays in place |
| `Send a copy to Telegram` | Duplicate notifications to the Telegram bot of the instance |

### What daily summaries include

- `UnitDailySummary` lists only your units with errors.
- Admins and the owner also receive `InstanceDailyState` for server errors.

The server skips each summary if there were no relevant errors in the last 24 hours. You receive operation results regardless of this setting.

## Message language

On versions 1.7 and 1.8, the instance uses the language saved in your profile for new notifications and bot messages. If you have not saved a language, the server uses English.

Choose a language under `Account` → `Settings` → `Application` and select `Save`.

Existing messages keep their original text. Technical data and log entries may remain in their original language.

## Telegram

1. If the instance enables the Telegram bot (`pu_ff_telegram_bot_enable`), go to `Federation` → your favorite instance → `Telegram Bot` and [link your account](/development-pepeunit/mechanics/authentication#telegram).
2. In notification settings, enable `Send a copy to Telegram` and select `Save`.

The bot will send copies of notifications, including the [account archive key](/user/account#account-transfer).

Follow the link from the app to a private chat with the bot and select `Start`. Use `/help` for available actions and `/alerts` for the notification list.

- After account export, the bot sends the key after the word “Key”.
- If you open the notification through `/alerts`, look for the key in the result row of the table.
- If the menu expires, run the command again.

### If copies are missing

- Check that you linked the bot of your favorite instance and saved the preferences there.
- For DataPipe alerts, also check the `DataPipe` switch in your profile and the rule in the topic's YAML.
- List filters only change what you see.

## Resource limits

The owner receives `InstanceResourceLimit` when CPU or RAM usage exceeds 90%, or network speed or database size exceeds 90% of its configured limit.

- For PostgreSQL and ClickHouse, the alert shows the percentage, storage used, and the limit, for example `95.0% (9.50 of 10.00 GiB)`.
- Network speed is in MiB/s.

The server combines all exceeded limits into one alert at most once every 15 minutes.

Hide the type through `Filters` → `Notification type`. Usage history and monthly traffic are available in [instance resources](/deployment/instance-settings#resources).
