# Unit and program files

Open **Manage → Unit files**. The server builds the Unit environment and MQTT topics from the selected tag. It serves the firmware file from the selected tag's release.

| Path relative to `/api/v1` | Result |
| --- | --- |
| `GET /units/{uuid}/env` with `Accept: text/plain` | Ready-to-use `.env` |
| `GET /units/{uuid}/topics` | The `io_topics.yml` topic map |
| `GET /units/{uuid}/firmware/asset` with `repository_tag_uuid` and `asset_name` | The selected release asset or an HTTP redirect to the hosting service |

The device downloads the file using the full `asset_url` from the [Update](/developer/mqtt/default-mqtt-command#update) command. Use `Authorization: Bearer TOKEN` when requesting the instance URL. Install the executable or extract the publisher's archive. The Python client supports ZIP, TAR, TGZ, and TAR.GZ.
