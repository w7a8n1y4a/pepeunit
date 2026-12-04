# Git repository structure

The server reads [`unit.yml`](/developer/files/struct-unit-yml) from the root of the selected Git commit. GitHub or GitLab supplies the program and releases. Synchronization updates the local copy on the instance.

## Files

Path | Purpose
-- | --
`unit.yml` | Required manifest with metadata, environment declarations, and topics
`README.md` | Installation and usage instructions. [README generation](/developer/files/struct-readme)
Program code | Files for an interpreted Unit archive or source files for a build
`.pepeignore` | [Archive exclusions](/developer/files/struct-pepeignore)
`.gitignore` | [Local files and secrets](/developer/files/struct-gitignore) that Git skips
`LICENSE` | The program license

## Files on the device

The instance generates `.env` for the individual Unit and delivers it in the [archive](/developer/files/struct-archive-update). Subscription and publication addresses come separately in [`io_topics.yml`](/developer/files/struct-io-topics-yml). Download compiled programs from the [release](/developer/release-assets).
