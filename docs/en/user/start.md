# Getting started

Open Pepeunit in a browser at the instance address. Find installers in About. This client release requires a 1.6.x server.

## Choosing an instance

The web build picks an instance automatically when the deployment sets `INSTANCE_URL`. The button above the account opens the favorite instance. If you have not chosen one yet, the button opens `Network`. On a phone, the button is also in the top bar. To switch instances, find the instance in `Network`, open its card, and select `Make favorite`. [Choosing an instance](/user/network#favorite-instance).

## Account

Sign in with the account's private key.

1. `Account` → `Registration` → `Generate key`
1. `Account` → `Download key` and hide the file: without it you cannot get back into the account
1. Next time: `Account` → `Login` → `Load key`

One key works for all instances. More: [Account](/user/account).

## Sections

Section | What it is for | When it is available
-- | -- | --
`Account` | Key, profile, app settings | Always
`Network` | Choosing an instance, users, management | Always
`Home` | Overview and public dashboards of the favorite instance | When an instance is selected
`Tools` | Manifest validation, README generator | When an instance is selected
`Documentation` | Usage and deployment guides | Always
`About` | Version, updates, client downloads | Always
`Repositories` | [Repo](/user/repo) with programs for devices | After signing in on the favorite instance
`Units` | [Unit](/user/unit/create-unit), their inputs, outputs, and data | After signing in on the favorite instance
`Dashboards` | [DataPipe charts](/user/dashboards) | After signing in
`Alerts` | [List of notifications](/user/alerts) | After signing in, if notifications are enabled on the instance

## First Unit

1. [Add a Repo](/user/repo) with a program and `unit.yml`, or find one with the `With manifest` filter
1. [Create a Unit](/user/unit/create-unit) from this `Repo`
1. [Fill in the environment variables and run the Unit on a device](/user/unit/create-physic-unit)
1. [Watch logs and values](/user/unit/manage), [link Units to each other](/user/unit/io)

What a `User` can do, and what `Admin` and `Owner` can: [Roles](/development-pepeunit/mechanics/roles).

## How the screen works

The workspace sections are in the left sidebar. On a phone, open them with the menu button. The account is at the bottom of the sidebar or on the right of the top bar on a phone.

- The client version is shown to the right of Pepeunit in the menu. Select it to open About.
- Open global search from the navigation panel or press Ctrl/Cmd+K. Find records on the selected instance and instances known to the client.
- Search, filters, and pagination are above the results.
- The DataPipe editor has its own page. Choose Check or Save to see YAML errors.
- Hold an action to open its tip. Middle-click a result to open it in a new browser tab.
