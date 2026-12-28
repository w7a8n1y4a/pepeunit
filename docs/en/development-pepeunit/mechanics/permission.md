# Access to Units and UnitIOs

## Access in 1.7

The server checks the token type, role and resource ownership on each request. Version 1.7 removes the `Permissions` section. Requests to `/api/v1/permissions` return `404`.

| Caller | Access |
| --- | --- |
| Guest | Cannot read Unit or topic lists and cards |
| User | Sees only a [summary](/development-pepeunit/mechanics/visibility) of another user's Unit or topic. This also applies to `Admin` and `Owner` |
| Creator | Reads state, changes settings and manages their own Units and topics |
| Unit | Reads its own data and topics with a `Unit` token |

## What a link allows

On one instance, the creator of both Units can [link an output to an input](/user/unit/io#links) directly. If the creators or instances differ, the output creator signs a proposal and the input creator countersigns it. The link allows messages to travel along that route. The creators retain control of their Units and access to their secrets.

## Access grants in 1.6

In 1.6 a `Permission` connects an agent (`User` or `Unit`) to a private resource (`Unit` or `UnitIO`). The resource creator can grant the agent read access. Other actions depend on [visibility and the operation](/development-pepeunit/mechanics/visibility).

1. Open a Unit you created or its IO and choose `Access`.
2. Tap `Add`.
3. Choose the agent type and find the user or Unit.

The `POST /permissions` API takes `agent_uuid`, `agent_type`, `resource_uuid`, and `resource_type`. The resource creator reads grants through `GET /permissions`.

Tap an entry to revoke access. Recipients can also remove their own grants. For `DELETE /permissions`, pass `agent_uuid` and `resource_uuid` in the query string.
