# MQTT messages and compatibility

[`unit.yml`](/developer/files/struct-unit-yml) declares each topic's contract. To publish, use the address and QoS from [`io_topics.yml`](/developer/files/struct-io-topics-yml) and send the payload with the declared codec.

## Codecs

Codec | In MQTT | In the value editor and HTTP
-- | -- | --
`json` | UTF-8 bytes containing JSON | A string containing JSON text
`utf8` | UTF-8 text | The same text
`raw` | Binary bytes | A Base64 string

An invalid format or out-of-contract value becomes a UnitIO processing error.

| Task | Input endpoint | Result |
| --- | --- | --- |
| Validate | `POST /api/v1/unit-io/{uuid}/messages/validate` | Returns 204 on success |
| Send once | `POST /api/v1/unit-io/{uuid}/messages` | Publishes without replacing the stored value |
| Send and save | `PATCH /api/v1/unit-io/{uuid}/state` | Publishes and stores the input value |

Pass the value in the JSON field `state` for all three requests.

### Sending examples

1. Use the input UUID and send the creator's JWT in `x-auth-token`.
2. Test the body with `messages/validate` and then send it with `messages`.

These examples use [universal_test_unit](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/unit.yml).

| Input | HTTP request body | MQTT payload |
| --- | --- | --- |
| `input_counter` | `{"state":"42"}` | JSON number `42` |
| `control` | `{"state":"{\"action\":\"set\",\"value\":3}"}` | `{"action":"set","value":3}` |
| `text_input` using `json` | `{"state":"\"hello\""}` | String `"hello"` including quotes |
| `binary_input` | `{"state":"AAH/"}` | Three bytes `00 01 FF` |

- With `codec: utf8`, the text `hello` takes five bytes and the device receives no quotes.
- Saving via `PATCH` is disabled for the standard `update` input. Use the [firmware update command](/developer/mqtt/default-mqtt-command#update).

## Link compatibility

The server compares Output to Input using the selected tags.

`POST /api/v1/io-links/validate` takes `output_uuid` and `input_uuid` and returns `compatible`, `depends_on_value`, `issue`, and `path`. Link creation runs the same checks.

Rows show output types and columns show input types. ✓ means the types allow a link when the schemas satisfy the applicable constraints. ? means delivery depends on the message value. — marks an incompatible pair.

| Output → Input | `bool` | `int` | `float` | `string` | `object` | `array` | `any` | `bytes` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `bool` | ✓ | ✓ | ✓ | — | — | — | ✓ | — |
| `int` | ✓ | ✓ | ✓ | ✓ | — | — | ✓ | — |
| `float` | ✓ | ✓ | ✓ | ✓ | — | — | ✓ | — |
| `string` | — | — | — | ✓ | — | — | ✓ | — |
| `object` | — | — | — | — | ✓ | — | ✓ | — |
| `array` | — | — | — | — | — | ✓ | ✓ | — |
| `any` | ? | ? | ? | ? | ? | ? | ✓ | — |
| `bytes` | — | — | — | — | — | — | — | ✓ |

### Converting values

- `false` and `true` convert to `0` and `1`.
- When converting to `bool`, zero becomes `false` and other numbers become `true`.
- When converting `float` to `int`, the server rounds to the nearest integer and rounds halves away from zero.
- `int` and `float` can also be sent as decimal strings.
- For numeric fields with compatible UCUM units, the server applies scale and offset before converting to the input's numeric type. The converted output range must fit the input range.
- Object fields, variants, array element types, and lengths are checked recursively.
- The output must provide the required input fields. Field presence and support for `null` are checked separately.
- With `selected-link`, the server selects the input from `input_uuid` and compares its contract with `data`.

On delivery, the server validates the resulting value against the input schema, including allowed values and length limits. For a `string → any` link, set `codec: json` on the output to send a JSON string.

Created links appear on the [input card](/user/unit/io#links). [DataPipe](/user/datapipe/datapipe) applies its filters and storage policy to processed values.

## Sending between Units in 1.8

1. In **Links**, connect a test Unit's `temperature_celsius` output to another Unit's `temperature_kelvin` input.
2. Publish `{"readings":[0,25]}` to your own output.
3. The receiving input should get 273.15 and 298.15 in kelvins.

The recipient subscribes to its own input using that input's QoS.

**If a message does not arrive**

An `Active` link means that both sides have agreed to it. The server also checks whether UnitIO processing is allowed at each end. Check the [topic creators’ limits](/user/account#balance) and whether calibration is running on either instance. Send a new test value when processing resumes. When estimating usage, account for the [number of deliveries and weight of cross-instance messages](/development-pepeunit/mechanics/billing#unitio-messages).

**Creating a link**

- Create links between two of your own local topics with `POST /api/v1/io-links`.
- Agreements across owners and instances use `/api/v1/federation/links`.
- Wait for `Active` status. A `Pending` link cannot yet carry messages.

**Addressed delivery**

For `selected-link`, put the destination input UUID in `input_uuid`. The recipient gets the converted `data` value.

The device can stay on its own instance's broker.
