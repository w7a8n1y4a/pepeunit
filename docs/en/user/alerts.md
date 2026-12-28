# Alerts

The `Alerts` section is available after signing in if the instance has the `pu_ff_notification_enable` flag on. A `Notification` is visible only to its recipient. Types, recipients, and sources: [Operations and notifications](/development-pepeunit/mechanics/operations#notifications).

## List

New notifications appear on their own, there is no need to refresh the screen. Each row shows the type, the time, and a short text. Select a notification to mark it as read and open its text beside the list. On a narrow screen, its text opens on a separate page.

Text search, pagination, and `Read all` are above the list. Open `Filters` to choose read status or notification types. Available types depend on your role.

The time is shown in the time zone from `Account` → `Settings` → `Application`.

## Settings

Open `Account` → `Settings` → `Notifications`. To apply your changes on your favorite instance, open [Profile sync](/user/account#profile-sync) and select `Send`.

Setting | What it means
-- | --
`Daily summaries` | Receive `UnitDailySummary` and `InstanceDailyState`
`UTC time` | When to send the summaries. Select hours and minutes separately
`DataPipe` | Receive `DataPipeAlert`: an [alerts](/user/datapipe/datapipe#alerts) rule fired. The rule itself does not change
`Send a copy to Telegram` | Duplicate notifications to the Telegram bot of the instance

Operation results cannot be turned off.

The owner receives `InstanceResourceLimit` when CPU, RAM, network speed, or database usage exceeds 90% of the relevant limit. Hide the type through `Filters` → `Notification type`. Usage history and monthly traffic are available in [instance resources](/deployment/instance-settings#resources).

If the instance has the Telegram bot enabled (`pu_ff_telegram_bot_enable`), link it: `Network` → the card of the favorite instance → `Telegram Bot`, then turn on `Send a copy to Telegram`. Linking is described in [Key sign-in](/development-pepeunit/mechanics/authentication#telegram).
