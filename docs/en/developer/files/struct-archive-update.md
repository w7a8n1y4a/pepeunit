# Installation files

Open **Installation** on the Unit page. The release asset, `.env`, and MQTT topic map appear at the top. The guide below comes from `docs.installation` in the selected tag's `unit.yml`.

## Downloading via the API

The table uses the Unit UUID for `uuid`.

- Send the creator's token in `x-auth-token`.
- A device requests its own files with `PU_AUTH_TOKEN`.
- For the release asset the instance also accepts `Authorization: Bearer TOKEN`. On a 307 response, follow the URL in `Location`.

| Path relative to `/api/v1` | Result |
| --- | --- |
| `GET /units/{uuid}/env` with `Accept: text/plain` | Ready-to-use `.env` |
| `GET /units/{uuid}/topics` | The `io_topics.yml` topic map |
| `GET /units/{uuid}/firmware/asset` with `repository_tag_uuid` and `asset_name` | The selected release asset or an HTTP redirect to the hosting service |
| `GET /units/{uuid}/firmware/documentation` | Installation guide, operation guide, and diagram link from the selected tag |

The device downloads the file using the full `asset_url` from the [Update](/developer/mqtt/default-mqtt-command#update) command.

Install the executable or extract the publisher's archive. The Python client supports ZIP, TAR, TGZ, and TAR.GZ.

## First startup

1. On the Unit page select the branch, tag and appropriate [release asset](/developer/release-assets).
2. Complete and save the settings.
3. Use this Unit's full [`.env`](/developer/files/struct-env-json). Check that `PU_TAG_VERSION` matches the downloaded program.
4. Follow the author's instructions.
   - A desktop program usually reads `.env` from its working directory.
   - A microcontroller needs the documented partition layout and provisioning method.
   - With REST enabled, the SDK usually retrieves the [topic map](/developer/files/struct-io-topics-yml) automatically.
5. Check the tag and uptime in `state`. Send a test command and verify the device's response.

## Checking an update

- `GET /units/{uuid}/firmware` returns the selected `uuid` and `tag_name`.
- Before serving the file the server compares the tag UUID and asset name with the Unit's current selection. If either has changed, request a fresh command.
- Strip authorization headers on redirects to another scheme, host or port.

1. Stage the download separately from the running program.
2. Follow the platform's integrity checks and match the new environment's tag against the command.
3. Keep a working copy for rollback.
4. Report the new tag after the installed version starts.
