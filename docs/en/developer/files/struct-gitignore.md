# .gitignore

Keep source code and [`unit.yml`](/developer/files/struct-unit-yml) in Git. Ignore the environment file containing the token, local project files, and cached topic maps.

## Example

```gitignore
.env
io_topics.yml
.venv/
.idea/
tmp/
```

Use [`.pepeignore`](/developer/files/struct-pepeignore) to control which server-side files reach the device.
