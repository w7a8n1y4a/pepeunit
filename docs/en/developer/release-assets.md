# Builds for different platforms

For a compiled Unit, set `search.execution_type: compiled` in [`unit.yml`](/developer/files/struct-unit-yml). Attach builds to a GitHub or GitLab release whose tag points to the corresponding commit. Repository synchronization loads the releases and their assets.

## How a build is selected

1. The creator picks a platform from the release files. `target_firmware_platform` holds the asset name.
2. A compiled Unit needs a tagged commit. The server checks that the release carries a build for the selected platform.
3. [`Update`](/developer/mqtt/default-mqtt-command#update) includes `compiled_firmware_link`. The program or bootloader applies the new file and reports the installed commit in its state.
4. The [environment archive](/developer/files/struct-archive-update) contains `.env`. Download the program separately from the release.

## Names across releases

Keep a stable build name for each platform, such as `linux-amd64`, `macos-arm64`, or `esp32c3.bin`. A release that omits the required name cannot be applied to that Unit. Use the release tag to carry the version.
