# Git repository structure

Pepeunit reads [`unit.yml`](/developer/files/struct-unit-yml) from the root of the selected tag through the GitLab or GitHub API. Synchronization fetches branches, tags, and release asset links.

## Files

Path | Purpose
-- | --
`unit.yml` | Required manifest with metadata, environment declarations, and topics
`README.md` | Installation and usage instructions. [README generation](/developer/files/struct-readme)
Program code | Source files for the program or release build
`.gitignore` | [Local files and secrets](/developer/files/struct-gitignore) that Git skips
`LICENSE` | The program license

## Files on the device

Pepeunit supplies `.env` and `io_topics.yml` for each Unit. The developer publishes the program as a [release asset](/developer/release-assets).

## How an instance reads versions

1. The instance queries the hosting API for branches, tags and releases.
2. For each tag it checks which branches contain its commit and reads the root `unit.yml` at that revision.

Editing the branch tip leaves previously published versions unchanged. Create a new tag for the next version.

### Selecting a version

- In manual mode you can select a tag with a valid manifest on the target branch and install the program yourself. This is useful while developing a Unit before publishing a file.
- For automatic updates specify a branch and the exact release asset name. A tag can belong to several branches, and a release can contain builds for multiple platforms.
- - If a 1.7 instance has disabled Unit creation from a repository, another sync leaves that restriction in place.
- For a private repository also check access to tags and release files.

### Example repositories

- Use the [universal manifest](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/unit.yml) to test types and links.
- The [ESP-IDF relay project](https://git.pepemoss.com/pepe/pepeunit/units/esp_idf/wifi_relay) includes wiring, board settings and installation steps.
