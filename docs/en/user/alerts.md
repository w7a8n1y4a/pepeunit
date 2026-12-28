# Alerts

The `Alerts` section is available after signing in. A `Notification` is visible only to its recipient. Types, recipients, and sources: [Operations and notifications](/development-pepeunit/mechanics/operations#notifications).

## List

New notifications appear automatically. Each row shows the type, time, and a short message. Select a notification to mark it as read and expand its details.

Text search, pagination, and `Read all` are above the list. Open `Filters` to choose read status or notification types. Available types depend on your role.

The time is shown in the time zone from `Account` → `Settings` → `Application`.

Long lines wrap to fit the screen. Copying a selection preserves the original text without adding line breaks.

## Settings

Open `Account` → `Settings` → `Notifications`. Changes take effect immediately on this device. To send them to your favorite instance, select `Save` at the bottom of the [Settings tab](/user/account#settings).

Setting | What it means
-- | --
`Daily summaries` | Receive summaries of errors over the last 24 hours
`UTC time` | When to send the summaries. Select hours and minutes separately
`DataPipe` | Receive `DataPipeAlert`: an [alerts](/user/datapipe/datapipe#alerts) rule fired. The rule itself does not change
`Send a copy to Telegram` | Duplicate notifications to the Telegram bot of the instance

`UnitDailySummary` lists only your units with errors. Admins and the owner also receive `InstanceDailyState` for server errors. The server skips each summary if there were no relevant errors in the last 24 hours. You receive operation results regardless of this setting.

## Message language

On version 1.7, the instance uses the language saved in your profile for new notifications and bot messages. If you have not saved a language, the server uses English. Choose a language under `Account` → `Settings` → `Application` and select `Save`. Existing messages keep their original text. Technical data and log entries may remain in their original language.

## Telegram

If the instance enables the Telegram bot (`pu_ff_telegram_bot_enable`), go to `Federation` → your favorite instance → `Telegram Bot` and [link your account](/development-pepeunit/mechanics/authentication#telegram). In notification settings, enable `Send a copy to Telegram` and select `Save`. The bot will send copies of notifications, including the [account archive key](/user/account#account-transfer).

## Resource limits

The owner receives `InstanceResourceLimit` when CPU or RAM usage exceeds 90%, or network speed or database size exceeds 90% of its configured limit. For PostgreSQL and ClickHouse, the alert shows the percentage, storage used, and the limit, for example `95.0% (9.50 of 10.00 GiB)`. Network speed is in MiB/s. The server combines all exceeded limits into one alert at most once every 15 minutes.

Hide the type through `Filters` → `Notification type`. Usage history and monthly traffic are available in [instance resources](/deployment/instance-settings#resources).
