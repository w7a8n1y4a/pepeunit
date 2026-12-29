# .gitignore

Keep source code and [`unit.yml`](/developer/files/struct-unit-yml) in Git. Ignore the environment file containing the token, local project files, and cached topic maps.

## Example

```gitignore
.env
.env.*
!.env.example
io_topics.yml
log.ndjson
build/
target/
.venv/
.idea/
tmp/
```

Select the device's program files in the packaging script and attach the archive to the release. [Release assets](/developer/release-assets)

Keep the rules that suit your project.

- Use fictitious values in `.env.example`.
- Also exclude generated images containing board-specific credentials.

## Pre-release checks

1. Before tagging, check `git status --ignored --short` and `git ls-files`.
2. Adding an ignore rule leaves previously tracked files in history. Rotate any credentials that were exposed.

3. Archivers and firmware builders may include files outside Git. Package an explicit file list and inspect the result with a command such as `unzip -l program.zip` or `tar -tf program.tar.gz`.
