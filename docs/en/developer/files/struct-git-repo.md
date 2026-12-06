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
