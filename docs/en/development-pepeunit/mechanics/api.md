# REST API 1.8.1

The REST base path is `/api/v1`. Paths in the tables below are relative to that base.

- **Interactive API reference.** Open `/docs` on your instance or use [Swagger on the development instance](https://devunit.pepeunit.com/docs).
- **OpenAPI schema.** Download it with `GET /api/v1/openapi.json`.

Version 1.7 removed the old `/redoc` and `/docs/oauth2-redirect` pages.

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

In 1.8, `GET /api/v1` returns `404`. Read the server version from the `version` field in the `GET /instance` response. This response no longer includes `name`, `description`, or `telegram_bot`.

- Use `Content-Type: application/json` for JSON bodies.
- Most lists with `offset` and `limit` return a named array and the total in `count` or `total_count`. Billing history returns an array without a count.
- `pu_instance_max_pagination_size` caps `limit`.
- Use the paths as shown in Swagger.

## Resources

- `/instance` covers the local server, and `/peers` covers its neighbors.
- `/units` covers the devices and their firmware, environment, state storage, and MQTT topic map.
- `/unit-io`, `/io-links`, `/data-pipes`, and `/unit-logs` cover inputs and outputs, links, telemetry, and logs.
- Use `/dashboards` for dashboards and `/repos` for repositories.

Version 1.7 removed the `Permissions` section and the `/permissions` route. The server checks [access to each operation](/development-pepeunit/mechanics/permission) based on role, agent type and resource ownership.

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

## Billing

Use the JWT for the instance that holds the account. Each server keeps its own balances and limits.

### Account and history

The client reads `feature_flags.pu_ff_billing_enable` and `settings.is_billing_initialized` from `GET /instance`. The first flag indicates whether billing is active. The second keeps the Wallet tab available after billing is disabled. See the [instance profile](/development-pepeunit/mechanics/federation#rates-and-daily-bonus) for rates and the daily bonus.

`GET /billing` returns the current user’s account. Monetary amounts are decimal strings in wei. Parse them as arbitrary-precision integers. Published instance rates can include fractions of a wei.

| Response fields | Meaning |
| --- | --- |
| `is_billing_enabled` | Whether billing is currently on. Users can still read balances and history after it is switched off |
| `bonus_balance_wei`, `main_balance_wei` | Remaining bonus and deposited funds |
| `base_message_price_wei`, `base_storage_price_wei` | Rates at `K = 1` per 3,600 weighted messages and per GB-hour. Decimal strings can include fractional wei. Both are `null` while billing is off |
| `daily_bonus_wei` | The level to which the server tops up the bonus at the start of each UTC day |
| `is_billing_bonus_only` | When `true`, charges cannot use the main balance |
| `billing_daily_limit_wei`, `spent_today_wei` | Daily spending cap and the total already debited from both balances today |
| `eth_address`, `eth_bound_at` | Current sender address and when it was linked. Both are `null` before linking |
| `instance_eth_address` | The instance’s ETH recipient address, if configured |

When billing is on, `GET /users` includes `bonus_balance_wei` and `main_balance_wei` in each list entry for the active owner. The bonus can be negative. Other roles, individual profiles at `GET /users/{uuid}` and federation responses omit both fields.

Send both fields with `PATCH /billing`. This example limits spending to bonuses and sets a daily cap of 240 Gwei.

```json
{
  "is_billing_bonus_only": true,
  "billing_daily_limit_wei": "240000000000"
}
```

The limit must contain 1–78 digits with no sign, decimal point or leading zeros. The string `"0"` stops spending. The response contains the updated account. The Gwei or ETH display preference stays on the client.

Use `GET /billing/history` with `kind=hours` for actual charges, `kind=deposits` for Ethereum deposits or `kind=bonuses` for manual bonus adjustments. Charges include only hours with a nonzero debit from the bonus or main balance.

| Parameter | Values |
| --- | --- |
| `instance` | `false` for personal history. `true` for instance history, including unassigned deposits. Instance history requires `Admin` or `Owner` |
| `search_string` | Case-insensitive search by user, UTC date and amount in wei. Deposit searches also match addresses, transaction hash, block number and block hash |
| `group_by` | `none` for individual transactions or `day` for UTC daily totals. Instance history also supports `user` and, for deposits, `wallet` by sender address |
| `group` | Pass a summary’s `group_key` with the same `group_by` to read the corresponding transactions. Omit with `group_by=none` |
| `sort`, `order` | Sort by `time` or `amount` in ascending `asc` or descending `desc` order |
| `offset`, `limit` | Starting offset and page size |

Example request for the instance owner.

```http
GET /api/v1/billing/history?kind=deposits&instance=true&group_by=user&sort=amount&order=desc&offset=0&limit=20
```

The response includes `total_count` for all matching transactions or groups before pagination. Each group in `items` includes its `group_key`, `operation_count`, total `amount_wei` and latest transaction time `occurred_at`. When grouping by user, the `unassigned` key identifies deposits without a linked account.

For the two history requests below, supply `offset` and `limit`, for example `?offset=0&limit=20`, within the instance page limit. Each response is an array ordered newest first. Advance `offset` by the number of rows received.

| Method | How to reconcile a record |
| --- | --- |
| `GET /billing/hours` | Read `weighted_messages` and `stored_bytes` for `hour_utc`. Compare `calculated_wei` with `bonus_debit_wei + main_debit_wei`. The cap in effect at settlement is recorded in `effective_daily_limit_wei` |
| `GET /billing/deposits` | Check `chain_id`, `tx_hash`, `block_number`, `block_hash`, `from_address`, `to_address` and `amount_wei`. The block timestamp is recorded in `confirmed_at` |

See [Billing and cost formulas](/development-pepeunit/mechanics/billing) for rates and a worked example. In the client, open [Wallet](/user/account#balance) → `History`.

### Link or replace a wallet

1. Send the new address in `eth_address` to `POST /billing/wallet/challenge`. Use a nonzero address with the `0x` prefix and 40 hexadecimal digits. The server checks the checksum for mixed-case addresses.
2. Read `message` and `expires_at`. Verify the domain, account UUID, public key hash, new address, previous address if replacing one, and `Chain ID: 1`. The message is single-use and expires in five minutes. A new request replaces the previous one.
3. Sign the exact `message` including line breaks with the **new** wallet using `personal_sign`. Send the same `eth_address` and the `signature` as `0x` followed by 130 hexadecimal digits to `POST /billing/wallet/bind`. The private key stays in the wallet.
4. Record the returned `eth_address` and `eth_bound_at`. Only one address is active. If the account or wallet binding changes while signing, refresh the account and request a new message.

### How the server credits ETH

The server tracks direct ETH transfers on Ethereum Mainnet to the current instance address. The server checks that the transaction succeeded, the `value` is positive, `to` matches the instance address and `from` differs from it. Transfers from the instance address to itself are skipped. ERC-20 tokens such as USDT and internal contract transfers do not count.

- A background job queries up to four RPC nodes in parallel every minute. It requires matching responses from at least two RPC nodes and processes up to 32 finalized blocks in sequence per pass. It shortens the wait when catching up and retries later on failure.
- The scan start time and last processed block are specific to the recipient address and chain. The server commits the deposits and scan position together. A repeated `chain_id` and `tx_hash` pair cannot credit a deposit twice.
- The sender’s binding at the block timestamp determines the receiving account. The old binding includes `bound_at` and excludes `replaced_at`. A transfer included in a block before replacement stays with the original account even if it finalizes later. A transfer without a matching binding stays unassigned. Linking later does not credit it retroactively.

### Instance management

| Method | Minimum role | Data |
| --- | --- | --- |
| `GET /billing/preview` | `Owner` | Returns recent `samples`, per-user hourly usage for the previous UTC day in `hours`, and `is_calibrating`. The client evaluates scenarios locally |
| `GET /billing/calibration` | `Admin` | Running state, effective `calibrated_ops_per_second`, timestamp `calibrated_at`, and previous `runs` with `steps` |
| `POST /billing/calibration` | `Owner` | Starts a run with no request body. Use the returned `operation_uuid` to find the run in the history |
| `POST /billing/bonus` | `Owner` | Send `user_uuid`, including your own, and a nonzero integer string in `amount_wei`. Positive values add bonuses, negative values deduct them. The bonus balance may become negative. The cap and main balance stay unchanged |
| `POST /billing/broadcast` | `Owner` | Send a `message` of 1–4,096 characters after trimming, with no null character. All active users receive an `OwnerAnnouncement` |

Use `GET /instance/settings` and `PATCH /instance/settings` to change pricing. Check the [billing prerequisites](/deployment/instance-settings#limits-and-billing) and [calibration requirements](/deployment/instance-settings#calibration). Calibration temporarily pauses regular UnitIO processing.

### Troubleshooting rejected requests

| Code | What to check |
| --- | --- |
| `342100` | Changing preferences, linking a wallet and granting bonuses require enabled billing. Refresh the instance state |
| `495103` | Check the amount format, instance settings or calibration prerequisites |
| `495126` | UnitIO sends are paused. Check for a calibration run, the topic creator’s remaining limit and spendable balance |
| `933114`, `933115` | The address is invalid, already linked or the current binding changed. Refresh the account |
| `100127`, `100129` | The challenge is invalid or the signature does not match the address. Request and sign a fresh message |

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
