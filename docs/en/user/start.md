# Getting started

Open Pepeunit in a browser at the instance address. Find installers in About. This client release supports server versions 1.6.x, 1.7.x and 1.8.x.

## Account

On first launch, choose between signing in and registering. Until this device has a key, you can open `Account`, `Documentation` and `About`.

Before following a link to a Unit or dashboard, sign in and choose the right instance.

- If you need a key, select `Registration` → `Generate key`. Open `Account` → `Overview` and select `Download key`. Keep the file in a safe place for future sign-ins.
- If you already have a private key file, select `Login` → `Load key` and choose the file.

:::tip
Use `pepeunit-ml-dsa-87.key` to sign in on another device. Generate a new key only for a separate account.

Matching logins across instances do not establish identity. Compare the public key hashes to check whether the accounts use the same key.
:::

## Choosing an instance

1. Once you have a key, select `Choose instance` and search by address in `Federation`.
2. If the address is missing, select `Add instance` to save it on your device.
3. Open the instance card and select [`Make favorite`](/user/network#favorite-instance).

When you sign in again, the client uses the saved favorite. On first use, the web app may take the address from `INSTANCE_URL`.

When you use a key on an instance for the first time, the client registers an [account](/user/account) with your public key if registration is open. If registration is closed, load the key of an existing account or choose another instance.

Starting with 1.8, the owner can enable charges for message processing and storage. Before starting your Units, compare [rates and daily bonuses](/user/network#limits-and-billing). Check your daily limit under [Account → Wallet → Balance](/user/account#balance). By default, you spend only bonus funds.

## Sections

| Section | What it is for | When it is available |
| --- | --- | --- |
| `Federation` | Find instances and choose a favorite | Once you load or generate a key |
| `Units` | [Unit](/user/unit/create-unit), their inputs, outputs, and data | After signing in on the favorite instance |
| `Links` | [Forward messages from an output to an input](/user/links) | After sign-in. On 1.6 the list is on each topic card |
| `Repositories` | [Repo](/user/repo) with programs for devices | After signing in on the favorite instance |
| `Dashboards` | [Charts and controls](/user/dashboards) | After sign-in on an instance with DataPipe enabled |
| `Alerts` | [List of notifications](/user/alerts) | After signing in |
| `Tools` | Manifest validation, README generator | After signing in |
| `Documentation` | Usage and deployment guides | Always |
| `About` | Version, updates, client downloads | Always |
| `Account` | Login and registration, profile, and settings | Always. Your profile and settings are available once you load or generate a key |

## First Unit

1. [Add a Repo](/user/repo) with a program and `unit.yml`, or find one with the `With manifest` filter
2. [Create a Unit](/user/unit/create-unit) from this `Repo`
3. [Fill in the environment variables and run the Unit on a device](/user/unit/create-physic-unit)
4. [Watch logs and values](/user/unit/manage), [link Units to each other](/user/unit/io)

See [Roles](/development-pepeunit/mechanics/roles) for the permissions of each user, administrator and owner.

## How the screen works

The workspace sections are in the left sidebar. On a phone, open them with the menu button. The account is at the bottom of the sidebar or on the right of the top bar on a phone.

- The client version is shown to the right of Pepeunit in the menu. Select it to open About.
- Open global search from the navigation panel or press Ctrl/Cmd+K. Find records on the selected instance and instances known to the client.
- Search, filters, and pagination are above the results.
- In a browser, hold `Ctrl` and scroll to zoom the page. Scroll sideways with the horizontal wheel or hold `Shift` and use the main wheel. Over a [dashboard canvas](/user/dashboards), these actions control the canvas.
- The DataPipe tab shows the editor once processing is enabled. Choose Check to see YAML errors before saving.
- Hold an action to open its tip. Middle-click a result to open it in a new browser tab.

## If a section is unavailable

- You only see sign-in and registration. Load your private key file. A different browser has its own storage.
- The profile opens but Units are unavailable. Check the address above your account. Choose an instance and wait for its card to load. If sign-in fails, check the server address and the version in the error message.
- The list is empty after switching addresses. Return to the original instance and clear filters. To move data, follow the [transfer procedure](/user/account#account-transfer).
