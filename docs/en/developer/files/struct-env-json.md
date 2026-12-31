# Unit environment

- **Configuration.** The creator [edits a .env template](/user/unit/create-physic-unit#environment-variables) with all the `env` keys from the selected tag's [`unit.yml`](/developer/files/struct-unit-yml).
- **Installation.** Download the complete, validated `.env` from **Installation** or through the API.

## Standard Pepeunit variables

Variables | Purpose
-- | --
`PU_DOMAIN`, `PU_HTTP_TYPE` | Specify the instance origin. The SDK appends the fixed `/api/v1` path to form the REST API URL, for example `https://unit.example.com/api/v1`
`PU_MQTT_HOST`, `PU_MQTT_PORT`, `PU_MQTT_KEEPALIVE`, `PU_MQTT_PING_INTERVAL` | Broker address and MQTT client settings
`PU_AUTH_TOKEN` | Unit token for HTTP and MQTT
`PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | Unit keys in Base64
`PU_TAG_VERSION` | Selected tag in the downloaded file. Running tag in the device state report
`PU_STATE_SEND_INTERVAL` | State reporting interval in seconds
`PU_MIN_LOG_LEVEL`, `PU_MAX_LOG_LENGTH` | Local device log settings

When assembling the file, the server supplies addresses, port, token, selected tag and instance settings for `PU_MQTT_KEEPALIVE` and `PU_STATE_SEND_INTERVAL`. These values override edits in the template.

**Defaults**

- `PU_MQTT_PING_INTERVAL` — 20 seconds.
- `PU_MIN_LOG_LEVEL` — `Info`.
- `PU_MAX_LOG_LENGTH` — 64 entries.

:::warning Save the environment before first installation
When `PU_SECRET_KEY` and `PU_ENCRYPT_KEY` are absent from stored settings, the instance generates keys during assembly. Until you save, another request may return different values.

Treat the file as a secret, restrict read access and keep it out of shared images.
:::

## Reading and editing

Paths are relative to `/api/v1`. Send the JWT in `x-auth-token`.

| Task | Request | Format |
| --- | --- | --- |
| Read the creator's template | `GET /units/{uuid}/env` | `Accept: text/x-dotenv`. Unset fields have placeholders |
| Save edits | `PATCH /units/{uuid}/env` | `Content-Type: text/plain; charset=utf-8`. Send `KEY=value` lines in the body |
| Install on the device | `GET /units/{uuid}/env` | `Accept: text/plain`. Complete, validated file. Requests with a Unit token always receive this format |
| Reset saved values | `DELETE /units/{uuid}/env` | No body |
| Estimate maximum length | `GET /units/{uuid}/env/max-size` | `max_chars` counts Unicode code points in the serialized `.env` |
| Read the schema as the creator | `GET /units/{uuid}/env/schema` | Declarations in `env_yml` |

### Compatibility with 1.6

In 1.7 and 1.8 the creator edits `KEY=value` lines. When sending to a 1.6 instance the client converts edits to JSON. All three versions use a device-side `.env` file.

- Without a specific `Accept` header, the creator receives the template as JSON.
- For `PATCH` with `Content-Type: application/json`, send the JSON object encoded as a string in `env_json_string`.

## File format

The `.env` file uses UTF-8. Each line is `KEY=value` followed by LF. The first `=` separates the key from the value.

| Value | How to write it |
| --- | --- |
| Empty string | `KEY=` |
| Number, boolean, `null` | No quotes |
| String with spaces, special characters or the spelling of a JSON literal | Double quotes and JSON escaping |
| Array or object | Compact JSON in single quotes. Inside these quotes escape backslashes and apostrophes with a backslash |

Use a [Unit library](/developer/libraries/framework) parser to retain the original types. [Environment assembly and validation](/development-pepeunit/mechanics/alg-env).

This excerpt from the [test Unit manifest](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/unit.yml) shows an integer, a string with a space, an empty string and a nested object.

```dotenv
DELAY_PUB_MSG=5
PUC_WIFI_SSID="Workshop 2"
PUC_WIFI_PASS=
TEST_PROFILE='{"label":"station","limits":[0,100]}'
```

Preserve these types when parsing on the device.

- `LABEL="123"` sends a numeric string. `COUNT=123` sends a number.
- `LABEL="null"` sends text. `LABEL=null` requires `nullable: true`.

Never execute the file as a shell script.

### Editor rules

1. Enter one unique schema key per line. Blank lines and whole-line comments starting with `#` are allowed. The editor rejects an entire JSON object.
2. Save the changes. The client checks syntax and the instance checks values against the manifest. A successful `PATCH` returns 204.
3. Send [EnvUpdate](/developer/mqtt/default-mqtt-command#envupdate) to apply changes to a running device.

## One-time file for moving a Unit in 1.7 and 1.8

Before moving, verify that the SDK can change addresses and credentials at runtime.

1. **On the new instance**, prepare a Unit with the same tag and a compatible manifest. Download the complete file from **Installation** without comments or blank lines.
2. **On the old instance**, upload the original file as the complete body of `POST /units/{uuid}/env/override` with the creator's token.
3. **Wait for validation.** The server checks size, required fields, types and the `PU_TAG_VERSION` match. A 204 response means the file is waiting for collection.
4. **Send `EnvUpdate`.** The first `GET /units/{uuid}/env` from the Unit itself consumes the one-time file.
5. **On the device**, reload the token, UUID, addresses and topic map. Restore subscriptions and check for `state` on the new instance.

:::info Cancellation and retry
Viewing the file as the creator leaves the pending file intact. The old Unit's stored settings remain unchanged.

- To cancel before collection, send `DELETE /units/{uuid}/env/override`.
- If delivery starts but the transfer fails, check device state and upload the file again if necessary.
:::
