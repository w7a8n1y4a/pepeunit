# Managing a Unit

Open `Units` and select a Unit. Search by name and filter your Units or all accessible Units by status and update mode.

The summary shows how many of your Units need attention, have an update available, failed to update, or are offline.

:::tip
A Unit is offline after more than one hour without a state report, counted from creation until its first report.
:::

| Section or action | What it does | Who can use it |
| --- | --- | --- |
| `Overview` | Device state, selected firmware, and the latest update. Shows the operation guide and diagram from `unit.yml` when provided | Creator. In 1.7 and 1.8 other users see a [summary](/development-pepeunit/mechanics/visibility) |
| `Repository` | The link below the avatar opens the parent repository | Subject to repository access |
| `Avatar` | Select or drop a square PNG, JPEG or WebP image. The same limits apply as for the [account avatar](/user/account) | Creator |
| `Installation` | The guide for the selected version and downloads for the [release asset, environment, and topic map](/developer/files/struct-archive-update) | Creator |
| `Environment variables` | [.env editor](/user/unit/create-physic-unit#environment-variables) with one `KEY=value` per line | Creator |
| `Inputs and outputs` | Lists [UnitIO](/user/unit/io). Topic search, direction filters, and page controls are above the list | Anyone who can see the Unit |
| `Commands` | Request an update to the selected tag, restart, sync logs, or refresh the environment and topics | Creator |
| `Logs` | Filter and download log entries | Creator |
| `Storage` | Read or download stored state | Creator |
| `Settings` | Name, visibility (1.6), branch, update mode, version, and release asset | Creator |
| `Create dashboard` | Generates an editable [dashboard](/user/dashboards) from the selected manifest | Creator, with DataPipe enabled on the instance |
| `Access` (1.6) | [Grants access](/development-pepeunit/mechanics/permission) to a private Unit | Creator |

## Unit status

- At the top of **Overview**, see the network, memory, clock, and CPU data from the latest [state message](/developer/mqtt/state-mqtt-send).
- The **Firmware** section has four cards for versions, branch, release asset, and the latest update.
- The operation guide and diagram appear at the bottom when provided by `unit.yml` for the selected tag.

In the Unit header, the creator can select `Update to latest tag` next to `Refresh` to request a firmware update for the configured branch and release asset.

## Settings

- Use `Save name` to rename the Unit.
- Use `Save settings` to save update options.

### Reviewing changes when switching tags

Before changing a manually selected version, the server compares the contracts. If fields change, the client displays the selected tag, the proposed tag, and the warnings.

- Close the dialog to cancel saving.
- Confirm to send the settings to the server, which validates the manifest and applies the [update rules](/development-pepeunit/mechanics/update-system#when-a-unit-updates).

Before confirming, check for missing inputs, outputs and environment fields.

- For example, if the tag removes the `temperature` output, check the [links](/user/links) and tiles that read it.
- If a variable changes type, prepare a replacement value in [`.env` format](/user/unit/create-physic-unit#environment-variables).

On 1.6 instances, making a Unit more private can also change the visibility of its UnitIO. [Visibility of a Unit and its UnitIO](/development-pepeunit/mechanics/visibility#unit-and-unitio).

## Control unit

Use **Commands** to send the five [standard commands](/developer/mqtt/default-mqtt-command). **Update to selected tag** uses the tag and release asset from the unit settings.

**Command sent** means the server has published the command. The update result appears in the overview after the device reports back.

| When to use it | Command |
| --- | --- |
| Install the selected tag | **Update to selected tag**. If the button is unavailable, check the release asset selection |
| Apply saved `.env` values | **Update environment** (`EnvUpdate`) |
| Refresh inputs and outputs after a change | **Update topics** (`IOTopicsUpdate`) |
| Request log entries buffered on the device | **Sync logs** (`LogSync`) |
| Restart the program on a responsive device | **Restart unit** (`Reset`) |

| Action | What it does |
| --- | --- |
| `Logs` | Filters messages by level. Scroll up to load older messages. The log can be downloaded |
| `Storage` | Reads and downloads [stored state](/developer/state-storage-unit) |
| `Delete unit` | Removes the Unit, its UnitIO and links after confirmation |

You can also send commands from a control tile. [Dashboard controls](/user/dashboards).

Logs are collected by DataPipe on the `log` output. The default retention is one day from receipt. The creator can change the [collection settings](/user/datapipe/datapipe#unit-logs).

## If the Unit did not update

1. Select **Refresh**. Compare the last report time with the time you sent the command. If the report is older, check power, networking and the device's MQTT connection.
2. If the device is responding, compare the installed and selected tags. Check the branch, release filename and platform.
3. For a local build without an asset, follow the [installation guide](/user/unit/create-physic-unit#installation).
4. If an update failed, check the [notification](/user/alerts) and **Logs**. Find the entries for that attempt and address the cause before trying again.
