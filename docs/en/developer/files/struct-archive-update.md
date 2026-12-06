# Unit and program files

Open **Manage → Unit files**. The server builds the Unit environment and MQTT topics from the selected tag. It serves the firmware file from the selected tag's release.

| Path relative to `/pepeunit/api/v1` | Result |
| --- | --- |
| `GET /units/env/{uuid}` with `Accept: text/plain` | Ready-to-use `.env` |
| `GET /units/io_topics/{uuid}` | The `io_topics.yml` topic map |
| `GET /units/firmware/asset/{uuid}` with `repository_tag_uuid` and `asset_name` | The selected release asset or an HTTP redirect to the hosting service |

The device downloads the file using the full `asset_url` from the [Update](/developer/mqtt/default-mqtt-command#update) command. Use `Authorization: Bearer TOKEN` when requesting the instance URL. Install the executable or extract the publisher's archive. The Python client supports ZIP, TAR, TGZ, and TAR.GZ.
