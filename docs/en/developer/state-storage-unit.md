# Unit state storage

A Unit has one state string that the instance stores [encrypted](/development-pepeunit/mechanics/cipher) in PostgreSQL. Use it for a small snapshot between runs.

- The creator and the Unit itself can read and write it.
- Open **Storage** on the Unit page to view its contents.

## API

The paths are relative to `/api/v1`. Send the token in `x-auth-token`.

Method | Action
-- | --
`PUT /units/{uuid}/storage` | Writes a JSON object with a string `state` field. Success returns 204
`GET /units/{uuid}/storage` | Returns the state as a JSON string. An empty string means empty storage

- Serialize an object or array to a string before writing.
- An empty string clears the state.
- `pu_instance_cipher_max_length` limits the number of characters. [Instance settings](/deployment/instance-settings).
- Each write replaces the whole string.

## Saving a counter

Suppose a device should resume from the last processed sequence number after a restart. Send the serialized snapshot as a string in the `PUT` body.

```json
{"state":"{\"version\":1,\"counter\":42}"}
```

The `GET` response is a single JSON string.

```json
"{\"version\":1,\"counter\":42}"
```

The SDK returns the string contents.

1. Decode the application JSON, check its format version and validate the counter range.
2. Use an initial value when a new Unit returns an empty string.
3. Handle connection failures separately so that a failed read cannot overwrite the snapshot with zero.

**Clearing and replacing data**

- Send `{"state":""}` to clear storage.
- If both the creator and the Unit write, the last write wins. Choose one writer.

Use the [MQTT state output](/developer/mqtt/state-mqtt-send#state) for current device measurements and [DataPipe](/user/datapipe/datapipe) for sample history.
