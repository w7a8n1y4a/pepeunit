# REST API 1.6

Open `/pepeunit/docs` on your instance. Its operations and schemas match that server version. The standard client uses the `/pepeunit/api/v1` base path. The paths below are relative to that prefix. [1.6.0 development instance OpenAPI](https://devunit.pepeunit.com/pepeunit/docs)

## Requests

Unauthenticated `GET /instances/current` returns the instance profile with version, flags, and limits. `GET /pepeunit` returns the server version. Applications send the agent token in the `x-auth-token` header. [Registration and tokens](/development-pepeunit/mechanics/authentication).

Use `Content-Type: application/json` for JSON bodies. Lists with `offset` and `limit` return a named array and the total in `count` or `total_count`. `pu_instance_max_pagination_size` caps `limit`. Some routes, such as `/units/log_list/`, include a trailing slash.

## Main changes in 1.6

| Methods | Purpose |
| --- | --- |
| `POST /unit_manifests/validate`, `POST /unit_manifests/readme` | Send `unit.yml` in the multipart `file` field. Validation returns an array of issues. README generation returns Markdown and requires a user token |
| `GET /units/io_topics/{uuid}` | Download the `io_topics.yml` map with addresses and QoS |
| `GET /units/env/{uuid}`, `PATCH /units/env/{uuid}`, `GET /units/env/{uuid}/max_size` | Use the typed environment. The creator reads JSON and saves values. The Unit receives text in the `.env` format |
| `POST /units/check_manual_update/{uuid}` | Preview a version change by branch and tag |
| `POST /unit_ios/check_input_state/{uuid}`, `POST /unit_ios/{uuid}/messages` | Check the input contract and publish without writing the stored value |
| `GET`, `POST /unit_ios/{uuid}/signals`, `GET`, `PUT`, `DELETE /unit_ios/{uuid}/signals/{signal_uuid}` | Manage an account's saved commands for an input |
| `PATCH /unit_ios/set_state_input/{uuid}` | Publish and store the input value |
| `POST /units/{uuid}/firmware_update` | Request an update to the selected firmware version. Use `latest=true` to select the latest published tag |
| `POST /unit_ios/check_link_compatibility`, `POST /unit_ios/create_link` | Check compatibility and create a link. Both bodies contain `output_uuid` and `input_uuid` |
| `GET /unit_ios/get_data_pipe_config_options/{uuid}` | Read allowed pipeline modes and options for an IO |
| `GET /unit_ios/{uuid}/resources` | Read usage history for an IO visible to the agent |
| `GET /instances/resources`, `GET /instances/resources/network_traffic` | Read resource samples and monthly traffic as `Owner` |

## Errors and background operations

Domain errors include an HTTP status, a descriptive `detail` field, and a numeric `error_code`. Resolve the code to a name through that instance's `GET /error_codes`. Request validation errors can return a `detail` array with `loc`, `msg`, and `type`. A successful `204` has an empty body.

The results of [background operations](/development-pepeunit/mechanics/operations) appear in `GET /notifications`. `GET /notifications/stream` delivers new events as `text/event-stream`.
