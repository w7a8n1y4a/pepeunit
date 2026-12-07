# MQTT messages and compatibility

[`unit.yml`](/developer/files/struct-unit-yml) declares each topic's contract. To publish, use the address and QoS from [`io_topics.yml`](/developer/files/struct-io-topics-yml) and send the payload with the declared codec.

## Codecs

Codec | In MQTT | In the value editor and HTTP
-- | -- | --
`json` | UTF-8 bytes containing JSON | A string containing JSON text
`utf8` | UTF-8 text | The same text
`raw` | Binary bytes | A Base64 string

An invalid format or out-of-contract value becomes a UnitIO processing error. To validate before publishing, use `POST /pepeunit/api/v1/unit_ios/check_input_state/{uuid}` with the JSON field `state`. Success returns 204. `POST /pepeunit/api/v1/unit_ios/{uuid}/messages` publishes the same body without replacing the stored state. `PATCH /pepeunit/api/v1/unit_ios/set_state_input/{uuid}` publishes and stores the value.

## Link compatibility

The server compares Output to Input using the selected tags. `POST /pepeunit/api/v1/unit_ios/check_link_compatibility` takes `output_uuid` and `input_uuid` and returns `compatible`, `depends_on_value`, `issue`, and `path`. Link creation runs the same checks.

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

- `false` and `true` convert to `0` and `1`. When converting to `bool`, zero becomes `false` and other numbers become `true`. When converting `float` to `int`, the server rounds to the nearest integer and rounds halves away from zero. `int` and `float` can also be sent as decimal strings.
- For numeric fields with compatible UCUM units, the server applies scale and offset before converting to the input's numeric type. The converted output range must fit the input range.
- Object fields, variants, array element types, and lengths are checked recursively. The output must provide the required input fields. Field presence and support for `null` are checked separately.
- With `selected-link`, the server selects the input from `input_uuid` and compares its contract with `data`.

On delivery, the server validates the resulting value against the input schema, including allowed values and length limits. For a `string → any` link, set `codec: json` on the output to send a JSON string.

Created links appear on the [input card](/user/unit/io#links). [DataPipe](/user/datapipe/datapipe) applies its filters and storage policy to processed values.
