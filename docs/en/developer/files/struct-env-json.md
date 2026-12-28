# Unit environment

The creator [edits a .env template](/user/unit/create-physic-unit#environment-variables) with every `env` key from the selected tag's [`unit.yml`](/developer/files/struct-unit-yml). The complete, validated `.env` file for the device is available in **Installation** and through the API.

## Standard Pepeunit variables

Variables | Purpose
-- | --
`PU_DOMAIN`, `PU_HTTP_TYPE` | Specify the instance origin. The SDK appends the fixed `/api/v1` path to form the REST API URL, for example `https://unit.example.com/api/v1`
`PU_MQTT_HOST`, `PU_MQTT_PORT`, `PU_MQTT_KEEPALIVE`, `PU_MQTT_PING_INTERVAL` | Broker address and MQTT client settings
`PU_AUTH_TOKEN` | Unit token for HTTP and MQTT
`PU_SECRET_KEY`, `PU_ENCRYPT_KEY` | Unit keys in Base64
`PU_TAG_VERSION` | Installed program tag reported by the device in its state
`PU_STATE_SEND_INTERVAL` | State reporting interval in seconds
`PU_MIN_LOG_LEVEL`, `PU_MAX_LOG_LENGTH` | Local device log settings

## Reading and editing

The paths below are relative to `/api/v1`.

- `GET /units/{uuid}/env` with `Accept: text/x-dotenv` returns the editor's `.env` template to the creator, including placeholders for unset fields.
- `PATCH /units/{uuid}/env` with `Content-Type: text/plain; charset=utf-8` accepts `KEY=value` lines in the request body. The server checks the values against the manifest and saves the changes.
- `GET /units/{uuid}/env` with `Accept: text/plain` returns the complete, validated `.env` for installation. The Unit receives this format when it requests its environment.
- The API still supports JSON for older clients. By default, the creator receives the template as JSON. For `PATCH` with `Content-Type: application/json`, the `env_json_string` field contains a JSON object encoded as a string.
- `DELETE /units/{uuid}/env` resets the saved values.
- `GET /units/{uuid}/env/max-size` returns `max_chars`, the calculated maximum length of the serialized `.env` in Unicode code points.

The `.env` file uses UTF-8. Each line is `KEY=value` followed by LF. The first `=` separates the key from the value. `KEY=` sets an empty string. Numbers, booleans, and `null` are unquoted. Strings with spaces or special characters, or strings that look like JSON literals, use double quotes and JSON escaping. Arrays and objects use compact JSON inside single quotes. Within these quotes, escape backslashes and single quotes with a backslash.

Use a [Unit library](/developer/libraries/framework) parser to retain the original types. [Environment assembly and validation](/development-pepeunit/mechanics/alg-env).
