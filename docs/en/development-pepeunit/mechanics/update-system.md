# Unit updates

## Unit update settings

| Field | Purpose |
| --- | --- |
| `is_auto_update_unit` | Automatically selects a new version. In manual mode, the server uses the specified commit |
| `is_only_tag_update` | Considers tagged commits for automatic updates |
| `target_branch`, `target_commit` | Branch and commit. Both are required when selecting manually |
| `target_firmware_platform` | Platform for a compiled release asset |
| `is_compilable_unit` | Whether the Unit is compiled, derived from the manifest's `search.execution_type` |

A compiled Unit requires a tag with a release and an [asset for its platform](/developer/release-assets). Enable `Tags` for automatic updates of compiled Units.

## How the selected version is computed

The server selects a commit from the current local Repo cache. In manual mode it checks `target_commit` on the selected branch. In automatic mode it takes the branch head or the latest eligible tagged commit. It reads `unit.yml` from that commit and checks the release asset when required. `GET /units/get_selected_version/{uuid}` returns the selected version. The device reports the installed commit in its [state](/developer/mqtt/state-mqtt-send).

## When a Unit updates

### Repo synchronization

Sync refreshes local branches, tags, releases, and `unit.yml` search metadata. Start it from the Repo card, through an instance-wide operation, or wait for the scheduled run at `:30` each hour. Size and interval limits are in [instance settings](/deployment/instance-settings).

### Unit update

After changing the selected version, the server reconciles inputs and outputs, rebuilds saved environment values, and sends [`Update`](/developer/mqtt/default-mqtt-command#update). Send the command manually through `Control unit` → `Commands`. The server processes Units with automatic updates at `:00` each hour. An `Admin` can start that operation on demand.

## Preview a manual update

For a pinned version, `POST /units/check_manual_update/{uuid}` compares the selected and target manifests and returns `selected_commit`, `target_commit`, and `warnings`. Warnings identify contract changes that may affect the environment and links. Review them before saving the version.

## What happens to UnitIOs and the environment

The server matches IOs by direction and name. Matching IOs retain their UUIDs and settings, new inputs and outputs get new records, and removed IOs disappear with their links. A type change can affect retained links. The environment is rebuilt [against the target manifest](/development-pepeunit/mechanics/alg-env).

## How Pepeunit confirms an update

`RequestSent` means the command was sent. `Success` arrives when the device reports the selected commit's SHA. `Error` indicates a send failure or confirmation timeout. The timeout is two state reporting intervals. [Manage a Unit](/user/unit/manage).
