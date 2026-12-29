# REST API 1.7

The REST base path is `/api/v1`. Paths in the tables below are relative to that base.

- **Interactive API reference.** Open `/docs` on your instance or use [Swagger on the development instance](https://devunit.pepeunit.com/docs).
- **OpenAPI schema.** Download it with `GET /api/v1/openapi.json`.

Version 1.7 removes the old `/redoc` and `/docs/oauth2-redirect` pages.

## Requests

[Sign in to the target instance](/development-pepeunit/mechanics/authentication) and send the JWT it issues in the `x-auth-token` header. The requests in this table require a `User`, `Admin`, or `Owner` token. The server returns `403` for requests without a token or with a `Unit` or `Backend` token.

| Method | Response |
| --- | --- |
| `GET /instance` | Instance version, state, flags, settings, counts, and contacts. `icon_uuid` identifies the avatar and `image_bin` contains the Base64-encoded PNG |
| `GET /error-codes` | Mapping between error codes and their names |
| `GET /icons/{uuid}` | Image in `image/png` format |
| `GET /icons` | Icons by UUID. The `icons` field is an object mapping UUIDs to Base64-encoded PNGs |

### Fetch multiple icons in one request

In `GET /icons`, repeat the `uuids` parameter for each icon. Pass 1 to 50 values, counting duplicates.

- Each matching icon appears once.
- If none match, the response is `{"icons":{}}`.
- An empty list, an invalid UUID, or too many values returns `422`.

```http
GET /api/v1/icons?uuids=80ef0c14-615e-4e78-b1cf-20443ed282da&uuids=b09de984-512b-46c9-bda2-18e3478388d9 HTTP/1.1
x-auth-token: <JWT>
```

### Version and response format

In 1.7, `GET /api/v1` returns `404`. Read the server version from the `version` field in the `GET /instance` response. This response no longer includes `name`, `description`, or `telegram_bot`.

- Use `Content-Type: application/json` for JSON bodies.
- Lists with `offset` and `limit` return a named array and the total in `count` or `total_count`.
- `pu_instance_max_pagination_size` caps `limit`.
- Use the paths as shown in Swagger.

## Resources

- `/instance` covers the local server, and `/peers` covers its neighbors.
- `/units` covers the devices and their firmware, environment, state storage, and MQTT topic map.
- `/unit-io`, `/io-links`, `/data-pipes`, and `/unit-logs` cover inputs and outputs, links, telemetry, and logs.
- Use `/dashboards` for dashboards and `/repos` for repositories.

Version 1.7 removes the `Permissions` section and the `/permissions` route. The server checks [access to each operation](/development-pepeunit/mechanics/permission) based on role, agent type and resource ownership.

### Units, manifests, and firmware

| Methods | Purpose |
| --- | --- |
| `POST /manifests/validate`, `POST /manifests/readme` | After signing in, send `unit.yml` in the multipart `file` field. Validation returns an array of issues. README generation returns Markdown |
| `GET /units`, `GET /units/overview` | List visible Units with an optional `status` filter, or read status counts for the signed-in user's Units |
| `GET /units/{uuid}/topics` | Download the `io_topics.yml` map with addresses and QoS |
| `GET /units/{uuid}/env`, `PATCH /units/{uuid}/env`, `GET /units/{uuid}/env/max-size` | [Unit environment](/developer/files/struct-env-json). The creator edits a `.env` template and the Unit receives the validated file. Older clients can use JSON |
| `POST /units/{uuid}/firmware/preview` | Preview a version change by branch and tag |
| `POST /units/{uuid}/firmware/update` | Request an update to the selected firmware version. Use `latest=true` to select the latest published tag |

### Inputs, outputs, and links

| Methods | Purpose |
| --- | --- |
| `GET /unit-io/{uuid}/schema` | Read the declaration (`yaml`) and message type (`value_type_yaml`) for a visible topic from the selected version's manifest |
| `POST /unit-io/{uuid}/messages/validate`, `POST /unit-io/{uuid}/messages` | Check the input contract and publish without writing the stored value |
| `GET`, `POST /unit-io/{uuid}/signals`, `GET`, `PUT`, `DELETE /unit-io/{uuid}/signals/{signal_uuid}` | Manage an account's saved commands for an input |
| `PATCH /unit-io/{uuid}/state` | Publish and store the input value |
| `POST /io-links/validate`, `POST /io-links` | Check compatibility and create a link. Both bodies contain `output_uuid` and `input_uuid` |

### Dashboards, telemetry, and resources

| Methods | Purpose |
| --- | --- |
| `POST /units/{uuid}/dashboard` | Create an editable dashboard from an owned Unit's selected manifest when DataPipe is enabled |
| `POST /dashboards/import` | Create a dashboard from an imported configuration |
| `GET /data-pipes/{uuid}/options`, `GET /data-pipes/{uuid}/samples` | Read allowed pipeline modes and stored samples for an IO |
| `GET /unit-io/{uuid}/resources` | Read usage history for an IO visible to the agent |
| `GET /instance/resources`, `GET /instance/traffic` | Read resource samples and monthly traffic as `Owner` |

## Federation lookups

Send requests to your own instance with your user JWT. Replace `{uuid}` with the peer UUID from `GET /peers`. The server sends the command to the trusted peer over [gRPC](/development-pepeunit/mechanics/federation#grpc).

| Method | Request body |
| --- | --- |
| `POST /federation/{uuid}/search-users` | `offset`, `limit` and optional filters such as `search_string` or `hash_public_key` |
| `POST /federation/{uuid}/search-units` | `offset`, `limit` and optional filters such as `search_string` or `creator_uuid` |
| `POST /federation/{uuid}/list-unit-io` | Only the `unit_uuid` of the selected Unit |

For both searches, `offset` starts at zero and `limit` ranges from 1 to 50. The older URLs for these three operations under `/peers/{uuid}/` remain available for compatibility.

## Errors and background operations

| Response | How to handle it |
| --- | --- |
| Operation error | Check the HTTP status, read `detail`, and look up the numeric `error_code` in `GET /error-codes` on this instance |
| Request validation error | If `detail` is an array, use `loc` for the field, `msg` for the description, and `type` for the error type |
| Success `204` | The body is empty. Skip JSON decoding |

The results of [background operations](/development-pepeunit/mechanics/operations) appear in `GET /notifications`. `GET /notifications/stream` delivers new events as `text/event-stream`.

## Links and signatures

- For two of your own Units on the same instance, call `POST /io-links/validate` followed by `POST /io-links`.
- On one instance, the output owner proposes a link to another owner. Across instances, either endpoint owner can propose. Each owner calls their own instance with its user JWT.
- Use `GET /federation/links` to list your connections and proposals.

### Preparing the contract

Choose one of two request shapes for `POST /federation/links/prepare`. The local UUID identifies a `UnitIO` topic on your Unit.

| Proposer | Request body fields | Fields in the returned `payload` string |
| --- | --- | --- |
| Output owner | `output_uuid` and the `input` object | `proposal_uuid`, `output` and `input`. The `initiator` field is absent |
| Input owner, external links only | `input_uuid` and the `output` object | The same three fields plus `"initiator":"Input"` |

This example requests a remote output from a local input. Replace the sample UUIDs and key fingerprints.

```json
{
  "input_uuid": "97371761-a316-4dae-a0a5-e376152ef14f",
  "output": {
    "instance_key_hash": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "unit_uuid": "f27e4443-3102-4c87-8ccf-376d145e977b",
    "unit_io_uuid": "4b36af68-1a76-4f06-91f9-2b98728874d9",
    "owner_key_hash": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  }
}
```

The `output` and `input` objects share the same format. Take `instance_key_hash` from the trusted peer’s card. Call `POST /federation/{uuid}/list-unit-io` for the selected `unit_uuid` and use the returned `owner_key_hash` and topic UUID. This works without a public peer address or a session on the peer.

### Signing and accepting

Check the proposer, owners, instances and both topics. Both owners sign the original UTF-8 bytes of the `payload` string with ML-DSA-87. Serializing the JSON again may change those bytes. Encode the signature in Base64.

| Step | Method | Data |
| --- | --- | --- |
| Propose | `POST /federation/links` | The proposer submits `payload` and `signature` |
| Accept | `POST /federation/links/{uuid}/accept` | The other owner verifies the proposer’s signature and sends their own `signature` |
| Redeliver | `POST /federation/links/{uuid}/send` | External links only. The proposer can resend a `Pending` proposal. The accepting owner can resend confirmation for an `Active` link |
| Delete | `DELETE /federation/links/{uuid}` | Use the local record UUID. A deleted signed link stops carrying data |

Use the local link `uuid` in the request path. To verify a proposal from `GET /federation/links`, select the key and signature for the proposing side. The key fingerprint must match that side’s `owner_key_hash` in `payload`.

- Output proposal — `output_public_key` and `output_signature`.
- Input proposal — `input_public_key` and `input_signature`.

The [Links screen](/user/links) shows both endpoints and the status. [Federation](/development-pepeunit/mechanics/federation) explains how proposals travel between servers.

## Environment, dashboards, and data transfer

| Goal | Request sequence |
| --- | --- |
| Edit program settings | `GET /units/{uuid}/env/schema` describes the fields. `PATCH /units/{uuid}/env` accepts `KEY=value` lines as `text/plain`. Follow the [merge rules](/development-pepeunit/mechanics/alg-env) |
| Move a running Unit | `POST /units/{uuid}/env/override` accepts the complete destination file as `text/plain`. Cancel before delivery with `DELETE` on the same path |
| Validate DataPipe | `POST /data-pipes/validate` checks a configuration. For validation and saving, upload YAML in the `data` multipart field. Use `GET` and `PUT /data-pipes/{uuid}/config` to read and save it. For history, use `/data-pipes/{uuid}/samples/csv` |
| Rename a dashboard | Read `GET /dashboards/{uuid}`, change `name`, and send the full document including `revision` and `tiles` via `PUT` on the same path. List entries only have previews. Fetch the latest dashboard on a revision conflict |
| Transfer user data | Save the body of `POST /account/export` as a file. Read the key from the private notification. Send `file` and `key` as `multipart/form-data` to `POST /account/import` using the recipient's JWT |

Each instance issues its own token and UUIDs. Fetch the Unit list again after import. See [Account transfer](/user/account#account-transfer) for the archive contents and how to switch running Units to the new instance.
