# Migrating Units from 1.5 to 1.6

Prepare a compatible repository version and device client before moving a Unit. For the instance itself, follow the [upgrade instructions](/deployment/docker/backup-update).

## Manifest and program

File or action in 1.5 | What to use in 1.6
-- | --
`schema_example.json` | Typed and bounded `input` and `output` entries in [`unit.yml`](/developer/files/struct-unit-yml)
`env_example.json` | Typed `env` fields in the same manifest
`pepeunit.toml` | `search` metadata, `docs` material, and field descriptions. The generator accepts `unit.yml`
`env.json` on the device | [`.env`](/developer/files/struct-env-json) from the archive or `GET /units/env/{uuid}` with a Unit token
`schema.json` | [`io_topics.yml`](/developer/files/struct-io-topics-yml) from `GET /units/io_topics/{uuid}`
`SchemaUpdate` | [`IOTopicsUpdate`](/developer/mqtt/default-mqtt-command#iotopicsupdate)
`GET /units/get_target_version/{uuid}` | `GET /units/get_selected_version/{uuid}`
Unit groups | [Search and local collections by UUID](/user/unit/groups)

## Verify the migration

1. Validate the manifest and register the new commit on a 1.6 instance.
2. Update the program or choose an [SDK](/developer/libraries/framework) that handles `.env`, the new map, and JSON commands.
3. Check commands, state publication, links, and DataPipe policies on a test Unit. Verify that the output and input types match.
4. After verification, move the necessary environment settings and links. Review the schema warnings in the preview when changing a pinned version.
