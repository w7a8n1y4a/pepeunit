# Getting started

Open Pepeunit in a browser at the instance address. Find installers in About. This client release supports server versions 1.6.x and 1.7.x.

## Account

Before you sign in with a key, all menu items are visible, including `Choose instance`. Only `Account`, `Documentation`, and `About` are available. Open `Account` to sign in or register.

- If you need a key, select `Registration` → `Generate key`. Open `Account` → `Overview` and select `Download key`. Keep the file in a safe place for future sign-ins.
- If you already have a private key file, select `Login` → `Load key` and choose the file.

## Choosing an instance

Once you have a key, select `Choose instance` and search by address in `Federation`. If the address is missing, select `Add instance` to save it on your device. Open the instance card and select [`Make favorite`](/user/network#favorite-instance).

If the web deployment sets `INSTANCE_URL`, the app selects that instance automatically once your key is loaded. The first time you use this key on an instance, the app registers an [account](/user/account) with your public key. Once signed in, it loads the instance details.

## Sections

Section | What it is for | When it is available
-- | -- | --
`Federation` | Find instances and choose a favorite | Once you load or generate a key
`Units` | [Unit](/user/unit/create-unit), their inputs, outputs, and data | After signing in on the favorite instance
`Repositories` | [Repo](/user/repo) with programs for devices | After signing in on the favorite instance
`Dashboards` | [DataPipe charts](/user/dashboards) | After signing in
`Alerts` | [List of notifications](/user/alerts) | After signing in
`Tools` | Manifest validation, README generator | After signing in
`Documentation` | Usage and deployment guides | Always
`About` | Version, updates, client downloads | Always
`Account` | Login and registration, profile, and settings | Always. Your profile and settings are available once you load or generate a key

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
