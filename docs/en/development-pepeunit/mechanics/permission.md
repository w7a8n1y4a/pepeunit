# Access to Units and UnitIOs

## Access in 1.7–1.8

The server checks the token type, role and resource ownership on each request.

Version 1.7 removed the `Permissions` section. Requests to `/api/v1/permissions` return `404`.

| Caller | Access |
| --- | --- |
| Guest | Cannot read Unit or topic lists and cards |
| User | Sees only a [summary](/development-pepeunit/mechanics/visibility) of another user's Unit or topic. This also applies to `Admin` and `Owner` |
| Creator | Reads state, changes settings and manages their own Units and topics |
| Unit | Reads its own data and topics with a `Unit` token |

## What a link allows

- On one instance, the creator of both Units can [link an output to an input](/user/unit/io#links) directly.
- On one instance, a link between different owners starts with a proposal signed by the output owner. The input owner accepts with a second signature.
- Across instances, either endpoint owner can start. Proposing requires a session only on the instance that hosts your Unit. Federation lets you select someone else’s input or output, including on a trusted instance without a public address. The remote Unit’s owner approves on their instance.

The link allows messages to travel along that route. The creators retain control of their Units and access to their secrets.

## Access grants in 1.6

In 1.6 a `Permission` connects an agent (`User` or `Unit`) to a private resource (`Unit` or `UnitIO`).

The resource creator can grant the agent read access. Other actions depend on [visibility and the operation](/development-pepeunit/mechanics/visibility).

### Granting access

1. Open a Unit you created or its IO and choose `Access`.
2. Tap `Add`.
3. Choose the agent type and find the user or Unit.

### Granting and listing access through the API

| Method | Caller and parameters |
| --- | --- |
| `POST /permissions` | The resource creator provides `agent_uuid`, `agent_type`, `resource_uuid` and `resource_type` |
| `GET /permissions` | The resource creator requests the list of grants |

### Revoking access

- Tap an entry to revoke access. Recipients can also remove their own grants.
- For `DELETE /permissions`, pass `agent_uuid` and `resource_uuid` in the query string.

## Diagnosing a denial in 1.7–1.8

1. **Identify the token.** The app supplies the current user's JWT. Firmware uses a token for one specific Unit. When switching instances, sign in to the destination.
2. **Check ownership.** Compare `creator_uuid` with the current user's UUID on the same instance.
   - Finding a Unit in search lets you select it for a link.
   - Reading its environment or changing DataPipe requires rights to the Unit.
3. **Check the path.** On a 1.8 server, `POST /permissions` returns `404`. Set up a [link](/user/links) for message delivery. Signing in again cannot restore the removed method.
4. **For an external link, check both conditions.**
   - Trust between instances allows the servers to communicate.
   - Both signatures authorize delivery from the specified output to the specified input. On acceptance, the client verifies the proposer’s signature and key fingerprint. The server checks ownership of the local topic and verifies the owners’ signatures.
