# Generate the Unit environment

## Algorithm

The server determines the [selected tag](/development-pepeunit/mechanics/update-system) and reads its manifest. It then builds the environment in the following order.

1. Start with `default` values from the manifest and dictionary.
2. Overlay saved values from the encrypted object and then the user's edits.
3. Generate missing `PU_SECRET_KEY` and `PU_ENCRYPT_KEY` values.
4. Insert current addresses, the token, instance settings, and `PU_TAG_VERSION`.
5. Keep the fields declared by the manifest or supplied by the contract dictionary.

## Editor template

The [.env editor](/user/unit/create-physic-unit#environment-variables) shows the creator every `env` key for the selected tag. When neither a value nor a `default` is available, the editor shows `KEY=null` for a `nullable: true` field, `KEY=` for other string fields, and `KEY=null` as a placeholder for other types. Names beginning with `PUC_` follow the same rules as other user-defined keys.

## Validation

Saving and downloading [`.env`](/developer/files/struct-env-json) check required fields, types, and manifest constraints. Fill in unset required fields before saving. An unset nullable field is exported to `.env` as `null`. An unset optional string is exported as an empty string if the schema allows it. An optional field without a valid value can be absent from `.env` even though its key appears in the editor. `GET /units/{uuid}/env/max-size` estimates the maximum `.env` length in Unicode code points from the declared constraints.

## Algorithm examples

### First environment

Open the editor, fill in required variables without defaults, and save. The saved object includes the generated keys. The server inserts `PU_TAG_VERSION` from the selected version on read.

### Version change

The server rebuilds the environment against the target manifest. New keys appear in the editor with defaults or placeholders. Keys removed from the manifest are dropped. Use the [manual update preview](/development-pepeunit/mechanics/update-system#preview-a-manual-update) for manual changes.

### Editing and reset

`PATCH /units/{uuid}/env` overlays supplied keys on the saved values. `DELETE /units/{uuid}/env` clears the saved object. To ask a running device to reload the environment, send [`EnvUpdate`](/developer/mqtt/default-mqtt-command#envupdate).
