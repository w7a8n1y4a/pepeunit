# Managing a Unit

Open `Units` → `Search` and select a Unit. Search by name and filter your Units or all accessible Units by visibility and update mode.

Cell | What it does | Who can use it
-- | -- | --
`Unit card` | Name, visibility, and tag. Tap to refresh | Anyone who can see the Unit
`Information` | Version, device state, and update result | Anyone who can see the Unit
`Repo card` | Opens the Unit's repository | Subject to repository access
`Inputs and outputs` | Opens [UnitIO](/user/unit/io) | Anyone who can see the Unit
`Settings` | Avatar, name, visibility, branch, updates | Creator
`Control unit` | Commands, logs, files, storage, and deletion | Creator
`Environment variables` | [JSON editor for the device environment](/user/unit/create-physic-unit#environment-variables) | Creator
`Access` | [Grants access](/development-pepeunit/mechanics/permission) to a private Unit | Creator

## Information

`Updates` shows the installed tag, the last update status, and its error. The creator also sees the tag selected by the server from the Unit settings. Network, memory, flash, time, and CPU frequency come from the latest [state message](/developer/mqtt/state-mqtt-send).

## Settings

Change the settings and tap `Save`. Before changing a manually selected version, the server compares the contracts. If fields change, the client displays the selected tag, the proposed tag, and the warnings. Close the dialog to cancel saving. Confirm to send the settings to the server, which validates the manifest and applies the [update rules](/development-pepeunit/mechanics/update-system#when-a-unit-updates).

Making a Unit more private can also change the visibility of its UnitIO. [Visibility of a Unit and its UnitIO](/development-pepeunit/mechanics/visibility#unit-and-unitio).

## Control unit

Cell | What it does
-- | --
`Commands` | Sends a [command](/developer/mqtt/default-mqtt-command) for firmware, environment, topics, log synchronization, or restart
`Logs` | Filters messages by level. Scroll up to load older messages. The log can be downloaded
`Unit files` | Downloads [the environment, topic map, and selected release asset](/developer/files/struct-archive-update)
`Storage` | Reads and downloads [stored state](/developer/state-storage-unit)
`Delete unit` | Removes the Unit, its UnitIO, links, and access grants after confirmation

The device receives commands over MQTT. If a command goes out without completing, check the device's last contact and its firmware's support for the command.

Logs are collected by DataPipe on the `log` output. The default retention is one day from receipt. The creator can change the [collection settings](/user/datapipe/datapipe#unit-logs).
