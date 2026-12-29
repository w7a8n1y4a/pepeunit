# Version selection and updates

- **Manual mode.** Choose a tag on a branch. The client sends `repository_tag_uuid` and, if you select a release asset, `target_firmware_asset`.
- **Automatic mode.** Choose a branch and a release asset name. The server selects a matching tag.

| Field | Purpose |
| --- | --- |
| `target_branch` | Branch used to select a release |
| `target_repository_tag_uuid` | Tag pinned in manual mode |
| `selected_repository_tag_uuid` | Computed tag used for the Unit environment, MQTT topics, and firmware |
| `current_repository_tag_uuid` | Tag reported by the device in the latest MQTT state |
| `target_firmware_asset` | Exact release file name. In manual mode `null` supports using the tag's schema with a local build |

## Repo synchronization

Pepeunit reads branches, tags, and releases through the GitHub and GitLab APIs.

- It stores each tag with a valid `unit.yml` in `repository_tags` under its unique `repo_uuid` and `tag_name`.
- The row contains the branches, `unit.yml`, release assets, and `release_publish_datetime`.
- GitHub supplies `published_at` and GitLab supplies `released_at`.

### What happens to a tag

| Event | Sync result |
| --- | --- |
| The author moves a tag to another commit | The server replaces `unit.yml` and applies the schema changes to Units using that tag |
| The author removes a tag or its `unit.yml` becomes invalid | The tag disappears from the available versions. If you pinned it manually, select another version in Unit settings |

Start synchronization from the repository card or wait until 30 minutes past the hour. If the hosting service returns an error, the previous snapshot stays available.

`repo.latest_release` and `repo.front_unit_yml_search` come from the same tag. The server chooses the latest published release with a valid manifest and assets on one of the repository's branches. If no such release exists, it uses an available tag's valid manifest for search.

### Check the selection through the API

| Method | What to check |
| --- | --- |
| `GET /repos/{uuid}/tags` | The tags page includes `has_release` and `asset_count`. Filter by tag name with `search_string` or restrict results to published releases with `releases_only` |
| `GET /repos/{uuid}/assets` | Asset names on the branch. Use `repository_tag_uuid` to narrow the results to one tag |
| `GET /units/{uuid}/firmware` | UUID and name of the tag selected for the Unit |

## Preview a manual update

Before a manual update, `POST /units/{uuid}/firmware/preview` compares the manifests and returns `selected_tag_name`, `target_tag_name`, and `warnings`.

## When a Unit updates

**Tag selection**

1. Automatic updates select a tag on the branch that has a valid `unit.yml` and the selected file.
2. The latest published release takes priority by `release_publish_datetime`.
3. Equal dates are ordered by tag name.

**Installation confirmation**

1. After applying the schema, the server can send [Update](/developer/mqtt/default-mqtt-command#update) when a published release asset is selected.
2. The device saves the installed tag in `PU_TAG_VERSION` and sends it in the MQTT `state.pu_tag_version` field.
3. The server looks up the tag in the Unit’s repository. If it matches the selection, the update status changes from `RequestSent` to `Success`.

## If a version does not change

| Symptom | Check |
| --- | --- |
| Git has a tag but the list does not | Check the selected branch, sync result, private repository access, and `unit.yml` at that tag |
| The tag appears but no update is offered | Verify the attached filename, release publication status, and Unit update mode |
| Preview shows warnings | Compare the environment fields and IO declarations at both tags. Check links and dashboard sources |
| The command was sent but the Unit still reports the old version | Check MQTT command delivery, file download, and the next Unit report. For automatic updates look for `FirmwareUpdateFailed` in [notifications](/user/alerts) |

For example, a Unit using `linux-arm64.tar.gz` cannot use a release that only includes `linux-amd64.tar.gz`. Keep a consistent [release filename](/developer/release-assets) per platform.
