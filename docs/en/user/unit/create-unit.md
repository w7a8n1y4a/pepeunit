# Create a Unit

[Add a repository](/user/repo) or find an existing one on your favorite instance.

- You need at least one tag with a usable `unit.yml`.
- Save your own credentials for a private project.
- Create a separate Unit for each physical device, even when both run the same firmware. Each needs its own token and topic map.

Open **Units → Create unit** or choose **Create unit** on the repository card.

1. Select a synchronized repository. If you opened the form from a repository card, that repository is already selected.
2. Enter a name of 4–20 characters using Latin letters, digits, dots, hyphens and underscores. On 1.6 instances, also select the visibility.
3. Choose a branch in **Updates**. The form selects it automatically if there is only one branch. Auto-update is on by default.
4. Choose one of the two modes.
   - **Auto-update**. In **Firmware**, choose the release asset for the Unit's platform. The server selects the latest published tag on the branch with a valid `unit.yml` and a file with that name.
   - **Manual selection**. To choose a tag manually, turn off auto-update and select **Choose version** in **Firmware**. For a local run, you can leave the release asset unset.
5. Select **Create**, fill in the required environment variables, then open [**Installation**](/user/unit/create-physic-unit#installation).

Change the branch, tag, or asset in the Unit settings. See [version selection and updates](/development-pepeunit/mechanics/update-system) for details.

## Choosing an update mode

Suppose two releases on `main` include `sensor-esp32.bin` and the newest release only contains `sensor-pico.uf2`.

- For an ESP32, choose the first file. Auto-update picks the latest release that has a matching asset for that platform.
- For a test device that needs a specific tag, choose manual mode.

### If the option you need is unavailable

- After changing a branch or mode, reselect the version or file if the form cleared it.
- If the list is empty, check [the branch, tag and sync status](/user/repo#if-a-version-is-missing).
- If the instance blocks creation for this project, contact the administrator.

## After creation

Open **Inputs and outputs** and check the topic names. The Unit now exists on the server. Its first state will appear when the device starts the program and reports back.

After installation, check the last report time and installed tag in the [overview](/user/unit/manage).
