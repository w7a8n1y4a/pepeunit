# Account

`Account` stores one key. You can use that key on different Pepeunit instances. The client opens a session on the [favorite instance](/user/network#favorite-instance) and registers the account there if the key is new to that instance. [How sign-in works](/development-pepeunit/mechanics/authentication).

| Cell | Action |
| --- | --- |
| `Registration` → `Generate key` | Creates an `ML-DSA-87` key pair on the device. Further generation is available two minutes after starting |
| `Login` → `Load key` | Loads a saved key from a selected or dropped file |
| `Download key` | Saves the key to a file |
| `Settings` | Opens the profile, application settings, and notifications |
| `Sign out` | Clears the local key and ends the session in the app |

:::danger
Keep a private key backup apart from the device. You need the key to sign in. Access to the key file gives access to the account.
:::

## Profile

In `Settings`, select a PNG through `Upload avatar` and edit the login. The login appears in user search.

`Send to favorite` sends the login, avatar, and notification preferences to the favorite instance. You can send the profile again after a minute. `Pull from favorite` loads profile and notification preferences from that instance.

## Application

`Settings` → `Application` sets the client language and time zone. The bundled docs have their own `RU` / `EN` switch.

## Notifications

Open `Settings` → `Notifications`. See [notification settings](/user/alerts#settings) for daily summaries, timing, and Telegram.
