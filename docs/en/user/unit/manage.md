# Managing a Unit

Open the `Units` catalog and select a Unit. Search by name and filter your Units or all accessible Units by visibility and update mode.

Section or action | What it does | Who can use it
-- | -- | --
`Overview` | Version, device state, update result, and nodes. Select `Refresh` to reload | Anyone who can see the Unit
`Repository` | The link below the avatar opens the parent repository | Subject to repository access
`Avatar` | Click the image to upload a 192 × 192 PNG | Creator
`Inputs and outputs` | Shows [UnitIO](/user/unit/io) on the overview. Topic search, direction filters, and page controls are above the list | Anyone who can see the Unit
`Settings` | Name, visibility, branch, update mode, version, and release asset | Creator
`Control unit` | Logs, files, storage, and deletion | Creator
`Environment variables` | [JSON editor for the device environment](/user/unit/create-physic-unit#environment-variables) | Creator
`Access` | [Grants access](/development-pepeunit/mechanics/permission) to a private Unit | Creator

## Unit status

The `Updates` tile in `Overview` shows the installed tag, the last update status, and its error. The creator also sees the tag selected by the server from the Unit settings. The other tiles show network, memory, clock, and CPU data from the latest [state message](/developer/mqtt/state-mqtt-send).

In `Overview`, the creator can select `Update to latest tag` to request a firmware update for the configured branch and release asset.

## Settings

Use `Save name` to rename the Unit. Use `Save settings` to save visibility and update options. Before changing a manually selected version, the server compares the contracts. If fields change, the client displays the selected tag, the proposed tag, and the warnings. Close the dialog to cancel saving. Confirm to send the settings to the server, which validates the manifest and applies the [update rules](/development-pepeunit/mechanics/update-system#when-a-unit-updates).

Making a Unit more private can also change the visibility of its UnitIO. [Visibility of a Unit and its UnitIO](/development-pepeunit/mechanics/visibility#unit-and-unitio).

## Control unit

Action | What it does
-- | --
`Logs` | Filters messages by level. Scroll up to load older messages. The log can be downloaded
`Unit files` | Downloads [the environment, topic map, and selected release asset](/developer/files/struct-archive-update)
`Storage` | Reads and downloads [stored state](/developer/state-storage-unit)
`Delete unit` | Removes the Unit, its UnitIO, links, and access grants after confirmation

Send commands from a control tile. [Dashboard controls](/user/dashboards).

Logs are collected by DataPipe on the `log` output. The default retention is one day from receipt. The creator can change the [collection settings](/user/datapipe/datapipe#unit-logs).
