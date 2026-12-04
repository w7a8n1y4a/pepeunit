# .pepeignore

For an interpreted Unit, the server packages the worktree of the selected commit. The root `.pepeignore` file defines exclusions in `.gitignore` syntax. The server adds the generated `.env` after applying those rules.

## Example

```gitignore
.git
.gitignore
.pepeignore
unit.yml
tests/
```

Keep documentation and license files in the archive when required for redistribution. The archive of a compiled Unit contains the environment. Publish the program files as [platform artifacts](/developer/release-assets).
