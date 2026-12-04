# MQTT messages and compatibility

[`unit.yml`](/developer/files/struct-unit-yml) declares each topic's contract. To publish, use the address and QoS from [`io_topics.yml`](/developer/files/struct-io-topics-yml) and send the payload with the declared codec.

## Codecs

Codec | In MQTT | In the value editor and HTTP
-- | -- | --
`json` | UTF-8 bytes containing JSON | A string containing JSON text
`utf8` | UTF-8 text | The same text
`raw` | Binary bytes | A Base64 string

An invalid format or out-of-contract value becomes a UnitIO processing error. To validate before publishing, use `POST /pepeunit/api/v1/unit_ios/check_input_state/{uuid}` with the JSON field `state`. Success returns 204. `PATCH /pepeunit/api/v1/unit_ios/set_state_input/{uuid}` publishes the value.

## Link compatibility

The server compares Output to Input using the selected commits. `POST /pepeunit/api/v1/unit_ios/check_link_compatibility` takes `output_uuid` and `input_uuid` and returns `compatible`, `depends_on_value`, `issue`, and `path`. Link creation runs the same checks.

- Numeric and boolean values can be converted. Float-to-int conversion chooses the nearest integer and rounds halves away from zero. Zero maps to false and nonzero values map to true.
- With compatible UCUM units on both sides, the server converts scale and offset. The result must fit the input range.
- Object fields, variants, array element types, and lengths are checked recursively. The output must provide the required input fields. Field presence and support for `null` are checked separately.
- Compatibility from `any` to a concrete JSON schema can depend on each message. Binary data passes between compatible `bytes` declarations.
- With `selected-link`, the server selects the input from `input_uuid` and compares its contract with `data`.

Created links appear on the [input card](/user/unit/io#links). [DataPipe](/user/datapipe/datapipe) applies its filters and storage policy to processed values.
