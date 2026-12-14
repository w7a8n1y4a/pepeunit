# Unit environment

The creator edits a JSON template with every `env` key from the selected tag's [`unit.yml`](/developer/files/struct-unit-yml). The device reads validated values from `.env`, available in the **Installation** tab and through the API.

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

- `GET /units/{uuid}/env` returns the JSON template to the creator. Unit requests and requests with `Accept: text/plain` receive validated `.env` text.
- `PATCH /units/{uuid}/env` accepts an `env_json_string` field containing a JSON object as a string. The server validates and stores the environment.
- `DELETE /units/{uuid}/env` resets the saved values.
- `GET /units/{uuid}/env/max-size` returns `max_chars`, the calculated maximum length of the serialized `.env` in Unicode code points.

The `.env` file uses UTF-8. Each line is `NAME=value` followed by LF. Numbers, booleans, and `null` are written as literals. Strings with spaces or special characters, or strings that look like JSON literals, use double quotes and JSON escaping. Arrays and objects use compact JSON inside dotenv single quotes. Use a [Unit library](/developer/libraries/framework) parser to retain the original types. [Environment assembly and validation](/development-pepeunit/mechanics/alg-env).
