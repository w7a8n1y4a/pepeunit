# Moving from pepeunit.toml

Move the Unit description, execution type, and platforms to the `search` section of [`unit.yml`](/developer/files/struct-unit-yml). Move installation and behavior instructions to `docs`. Put explanations for variables and topics in the `description` of their declarations.

Use `Library` → `Tools` to validate the new manifest and generate [`README.md`](/developer/files/struct-readme). [Changes when migrating from 1.5](/developer/migration-1-6).
