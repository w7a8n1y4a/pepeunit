# Release assets

To install and update a program through the instance, publish a GitHub or GitLab release for a tag with a validated [`unit.yml`](/developer/files/struct-unit-yml). Attach a file supported by the updater on the device.

## What to attach

| Program | Example name | Contents |
| --- | --- | --- |
| Python | `sensor.zip` | Code, resources and dependency metadata. The built-in SDK extracts ZIP, TAR, TGZ and TAR.GZ |
| Rust or Go | `sensor-linux-arm64` | Executable for the target OS and architecture. For multiple files choose an archive supported by your installer |
| ESP-IDF | `sensor-esp32c6.bin` | Built-in OTA expects an application image. Attach a separate initial image if provisioning requires one |

- Explain in `docs.installation` what to download for the first run and which file to select for updates.
- Keep the name stable for each platform across releases. Put the version in the tag.
- Exclude device-specific files, keys and logs from the build.

## Publishing and syncing

1. Check that the branch contains the tagged commit. Build that revision.
2. Attach the asset to the release on your Git host.
   - **GitHub.** Publish a release with an uploaded asset. The instance reads published releases with a publication date and assets in the `uploaded` state, skipping drafts.
   - **GitLab.** Upload the file, for example to the Generic Package Registry, and add a link under the release's `assets.links`. The link's `name` matters. The [GitLab CI example](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/.gitlab-ci.yml) publishes `universal.zip` under the name `Universal`.
3. Sync the repository. Check the branch, tag and exact name in the Unit settings.
   - Automatic selection finds published releases on that branch containing an asset of that name and chooses the most recent publication time.
   - Ties use ascending tag name in `C` order. Version numbers in tags do not determine priority.
4. Download the [installation files](/developer/files/struct-archive-update) for a test Unit. Publish the next tag and test [Update](/developer/mqtt/default-mqtt-command#update), checking confirmation via `state`.

## If the asset is missing

Send a user JWT in `x-auth-token`. Replace `{uuid}` with the repository UUID and `main` with the name of your branch.

1. Find the tag in `GET /api/v1/repos/{uuid}/tags?repo_branch=main&releases_only=true`.
2. Use its UUID in `GET /api/v1/repos/{uuid}/assets?repo_branch=main&repository_tag_uuid=…`.
3. Repeat the second request without `repository_tag_uuid` to list names across the branch.

**What to check on the Git host**

- Check the publication time, upload status and download access to the private project.
- Assets of future-dated releases become available when that time arrives.
- A source archive or CI job artifact on its own does not put an asset in the Unit selector.
