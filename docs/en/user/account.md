# Account

`Account` stores one key. You can use that key on different Pepeunit instances. The client opens a session on the [favorite instance](/user/network#favorite-instance) and registers the account there if the key is new to that instance. [How sign-in works](/development-pepeunit/mechanics/authentication).

| Action | Result |
| --- | --- |
| `Registration` → `Generate key` | Creates an `ML-DSA-87` key pair on the device. Further generation is available two minutes after starting |
| `Login` → `Load key` | Loads a saved key from a selected or dropped file |
| `Download key` | Saves the key to a file |
| `Sign out` | Clears the local key and ends the session in the app |

The client saves your key in the platform’s secure storage. If secure storage is unavailable, you can use a new key in the current session. After restarting the app, load it from your key file.

:::danger
Keep a private key backup apart from the device. You need the key to sign in. Access to the key file gives access to the account.
:::

## Profile

Your profile opens after you sign in with a saved key. The client automatically loads your login, avatar, and notification preferences from the favorite instance in the background.

Open `Account`. Click the avatar or drop a 192 × 192 PNG on it. To change the login, edit the field and select `Save`. The login appears in user search.

Under `Profile sync`, `Send to …` sends the saved login, avatar, and notification preferences to the named instance. You can send the profile again after a minute. `Load from …` loads the profile and notification preferences from that instance. `Download key` is in the header next to `Sign out`.

## Application

Set the client language and time zone in the `Application` section of the profile. The bundled docs have their own `RU` / `EN` switch.

## Notifications

The `Notifications` section is on the profile page. See [notification settings](/user/alerts#settings) for daily summaries, timing, and Telegram.
