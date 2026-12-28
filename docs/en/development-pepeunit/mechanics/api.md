# REST API 1.6

Open `/docs` on your instance for Swagger or request `GET /api/v1/openapi.json` for the schema. The REST API starts at `/api/v1`. The table below lists paths relative to it. [Development instance Swagger](https://devunit.pepeunit.com/docs)

## Requests

Unauthenticated `GET /instance` returns the local instance profile with version, flags, and limits. Peer addresses use `/api/v1/instance`. `GET /api/v1` returns the server version. Applications send the agent token in the `x-auth-token` header. [Registration and tokens](/development-pepeunit/mechanics/authentication).

Use `Content-Type: application/json` for JSON bodies. Lists with `offset` and `limit` return a named array and the total in `count` or `total_count`. `pu_instance_max_pagination_size` caps `limit`. Use the paths as shown in Swagger.

## Resources

`/instance` covers the local server, and `/peers` covers its neighbors. `/units` covers the devices and their firmware, environment, state storage, and MQTT topic map. `/unit-io`, `/io-links`, `/data-pipes`, and `/unit-logs` cover inputs and outputs, links, telemetry, and logs. Dashboard, repository, and access operations live under `/dashboards`, `/repos`, and `/permissions`.

| Methods | Purpose |
| --- | --- |
| `POST /manifests/validate`, `POST /manifests/readme` | Send `unit.yml` in the multipart `file` field. Validation returns an array of issues. README generation returns Markdown and requires a user token |
| `GET /units`, `GET /units/overview` | List visible Units with an optional `status` filter, or read status counts for the signed-in user's Units |
| `POST /units/{uuid}/dashboard` | Create an editable dashboard from an owned Unit's selected manifest when DataPipe is enabled |
| `POST /dashboards/import` | Create a dashboard from an imported configuration |
| `GET /units/{uuid}/topics` | Download the `io_topics.yml` map with addresses and QoS |
| `GET /units/{uuid}/env`, `PATCH /units/{uuid}/env`, `GET /units/{uuid}/env/max-size` | [Unit environment](/developer/files/struct-env-json). The creator edits a `.env` template and the Unit receives the validated file. Older clients can use JSON |
| `POST /units/{uuid}/firmware/preview` | Preview a version change by branch and tag |
| `GET /unit-io/{uuid}/schema` | Read the declaration (`yaml`) and message type (`value_type_yaml`) for a visible topic from the selected version's manifest |
| `POST /unit-io/{uuid}/messages/validate`, `POST /unit-io/{uuid}/messages` | Check the input contract and publish without writing the stored value |
| `GET`, `POST /unit-io/{uuid}/signals`, `GET`, `PUT`, `DELETE /unit-io/{uuid}/signals/{signal_uuid}` | Manage an account's saved commands for an input |
| `PATCH /unit-io/{uuid}/state` | Publish and store the input value |
| `POST /units/{uuid}/firmware/update` | Request an update to the selected firmware version. Use `latest=true` to select the latest published tag |
| `POST /io-links/validate`, `POST /io-links` | Check compatibility and create a link. Both bodies contain `output_uuid` and `input_uuid` |
| `GET /data-pipes/{uuid}/options`, `GET /data-pipes/{uuid}/samples` | Read allowed pipeline modes and stored samples for an IO |
| `GET /unit-io/{uuid}/resources` | Read usage history for an IO visible to the agent |
| `GET /instance/resources`, `GET /instance/traffic` | Read resource samples and monthly traffic as `Owner` |

## Errors and background operations

Domain errors include an HTTP status, a descriptive `detail` field, and a numeric `error_code`. Resolve the code to a name through that instance's `GET /error-codes`. Request validation errors can return a `detail` array with `loc`, `msg`, and `type`. A successful `204` has an empty body.

The results of [background operations](/development-pepeunit/mechanics/operations) appear in `GET /notifications`. `GET /notifications/stream` delivers new events as `text/event-stream`.
