# Version selection and updates

In manual mode the user selects a tag on a branch. The client sends `repository_tag_uuid` and, when a release asset is selected, `target_firmware_asset`. Automatic updates use a branch and a release file name.

| Field | Purpose |
| --- | --- |
| `target_branch` | Branch used to select a release |
| `target_repository_tag_uuid` | Tag pinned in manual mode |
| `selected_repository_tag_uuid` | Computed tag used for the Unit environment, MQTT topics, and firmware |
| `current_repository_tag_uuid` | Tag reported by the device in the latest MQTT state |
| `target_firmware_asset` | Exact release file name. In manual mode `null` supports using the tag's schema with a local build |

## Repo synchronization

Pepeunit reads branches, tags, and releases through the GitHub and GitLab APIs. It stores each tag with a valid `unit.yml` in `repository_tags` under its unique `repo_uuid` and `tag_name`. The row contains the branches, `unit.yml`, release assets, and `release_publish_datetime`. GitHub supplies `published_at` and GitLab supplies `released_at`.

A successful synchronization uses the Git repository as the source for tag data. When a tag name moves to another commit, the server replaces its `unit.yml` and applies schema changes to Units that select that tag. Tags that disappear or lose their valid `unit.yml` are removed from the catalog. If a Unit was pinned to one of these tags, choose a new version in its settings.

Start synchronization from the repository card or wait until 30 minutes past the hour. If the hosting service returns an error, the previous snapshot stays available.

`repo.latest_release` and `repo.front_unit_yml_search` come from the same tag. The server chooses the latest published release with a valid manifest and assets on one of the repository's branches. If no such release exists, it uses an available tag's valid manifest for search.

`GET /repo/tags/{uuid}` returns a page of tags with `has_release` and `asset_count`. Use `search_string` to match tag names and `releases_only` to restrict the list to published releases. `GET /repo/available_assets/{uuid}` returns asset names for a branch and accepts an optional `repository_tag_uuid` filter. `GET /units/get_selected_version/{uuid}` returns the chosen tag UUID and name.

## Preview a manual update

Before a manual update, `POST /units/check_manual_update/{uuid}` compares the manifests and returns `selected_tag_name`, `target_tag_name`, and `warnings`.

## When a Unit updates

Automatic updates select a tag on the branch that has a valid `unit.yml` and the selected file. The latest published release takes priority by `release_publish_datetime`. Equal dates are ordered by tag name.

After applying the schema, the server can send [Update](/developer/mqtt/default-mqtt-command#update) when a published release asset is selected. The device saves the installed tag in `PU_TAG_VERSION` and sends it in the MQTT `state.pu_tag_version` field. The server resolves the tag within the Unit's repository and sets `Success` for a sent update when the reported tag matches the selection.
