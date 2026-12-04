# Unit state storage

A Unit has one state string that the instance stores [encrypted](/development-pepeunit/mechanics/cipher) in PostgreSQL. Use it for a small snapshot between runs. The creator and the Unit itself can read and write it. In the client, open `Control unit` → `Storage` to see the content.

## API

The paths are relative to `/pepeunit/api/v1`. Send the token in `x-auth-token`.

Method | Action
-- | --
`POST /units/set_state_storage/{uuid}` | Writes a JSON object with a string `state` field. Success returns 204
`GET /units/get_state_storage/{uuid}` | Returns the state as a JSON string. An empty string means empty storage

Serialize an object or array to a string before writing. An empty string clears the state. `pu_instance_cipher_max_length` limits the number of characters. Each write replaces the whole string. [Instance settings](/deployment/instance-settings).
