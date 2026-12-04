# Generate the Unit environment

## Algorithm

The server determines the [selected commit](/development-pepeunit/mechanics/update-system) and reads its manifest. It then builds the environment in the following order.

1. Start with `default` values from the manifest and dictionary.
2. Overlay saved values from the encrypted object and then the user's edits.
3. Generate missing `PU_SECRET_KEY` and `PU_ENCRYPT_KEY` values.
4. Insert current addresses, the token, instance settings, and `PU_COMMIT_VERSION`.
5. Return the declared fields.

The creator receives this object in JSON. The device and firmware archive receive [`.env` text](/developer/files/struct-env-json).

## Validation

Saving, device reads, and archive generation check required fields, types, and manifest constraints. The creator can open a partial object and fill missing values. `GET /units/env/{uuid}/max_size` estimates the maximum `.env` size in Unicode code points from declared constraints.

## Algorithm examples

### First environment

Open the editor, fill required variables without defaults, and save. The saved object includes the generated keys. The server inserts the commit from the selected version on read.

### Version change

The server rebuilds saved environment values against the target manifest. New keys get their defaults when declared, and removed keys are dropped. Use the [manual update preview](/development-pepeunit/mechanics/update-system#preview-a-manual-update) for manual changes.

### Editing and reset

`PATCH /units/env/{uuid}` overlays supplied keys on the saved values. `DELETE /units/env/{uuid}` clears the saved object. To ask a running device to reload the environment, send [`EnvUpdate`](/developer/mqtt/default-mqtt-command#envupdate).
