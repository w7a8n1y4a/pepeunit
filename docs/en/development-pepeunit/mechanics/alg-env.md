# Generate the Unit environment

## Algorithm

The server determines the [selected tag](/development-pepeunit/mechanics/update-system) and reads its manifest. It then builds the environment in the following order.

1. Start with `default` values from the manifest and dictionary.
2. Overlay saved values from the encrypted object and then the user's edits.
3. Generate missing `PU_SECRET_KEY` and `PU_ENCRYPT_KEY` values.
4. Insert current addresses, the token, instance settings, and `PU_TAG_VERSION`.
5. Keep the fields declared by the manifest or supplied by the contract dictionary.

## Editor template

The [.env editor](/user/unit/create-physic-unit#environment-variables) shows the creator every `env` key for the selected tag. The same rules apply to `PUC_` keys. If there is no saved value or `default`, check the field type.

| Field | Editor | What to enter |
| --- | --- | --- |
| `nullable: true` | `KEY=null` | A value or `null` |
| Non-nullable string | `KEY=` | Text, or an empty string if allowed by the schema |
| Other non-nullable type | `KEY=null` | Replace the placeholder with a value of the declared type |

## Validation

Saving and downloading [`.env`](/developer/files/struct-env-json) check required fields, types, and manifest constraints.

1. Fill in all required fields.
2. An unset nullable field appears as `null` in the file. An optional string can be empty if the schema allows it.
3. Check the exported file. An optional key with no valid value can be missing even if the editor shows it.

`GET /units/{uuid}/env/max-size` estimates the maximum `.env` length in Unicode code points from the declared constraints.

## Algorithm examples

### First environment

Open the editor, fill in required variables without defaults, and save. The saved object includes the generated keys. The server inserts `PU_TAG_VERSION` from the selected version on read.

### Version change

The server rebuilds the environment against the target manifest.

- New keys appear in the editor with defaults or placeholders.
- Keys removed from the manifest are dropped.
- Use the [manual update preview](/development-pepeunit/mechanics/update-system#preview-a-manual-update) for manual changes.

### Editing and reset

- `PATCH /units/{uuid}/env` overlays supplied keys on the saved values.
- `DELETE /units/{uuid}/env` clears the saved object.
- To ask a running device to reload the environment, send [`EnvUpdate`](/developer/mqtt/default-mqtt-command#envupdate).

## One-time delivery during a move

The source Unit's saved settings and the complete destination file are stored separately.

1. Download the complete `.env` for the Unit on the destination instance.
2. Upload that file to the source instance using `POST /units/{uuid}/env/override` with the source Unit UUID and `Content-Type: text/plain`.

| Upload check | If the check fails |
| --- | --- |
| The file is valid UTF-8 and fits the instance limit | Download the text again and check its size. This endpoint rejects JSON and archives |
| `PU_TAG_VERSION` matches the source Unit's selected tag name | Align the versions before the move. Check the tag even if the release filenames are identical |
| All fields are declared and all required values pass manifest validation | Compare the schemas on both instances and correct the destination settings |

### After validation

The server encrypts the file and holds it for the Unit.

- **Before delivery**, you can cancel with `DELETE /units/{uuid}/env/override`. Downloads by a user leave the file ready for the Unit.
- **When the Unit downloads the file**, the server consumes it once. To retry, upload it to the source instance again.
- **After `EnvUpdate`**, wait for the first report on the destination before removing the old Unit.
