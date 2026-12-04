# Access to Units and UnitIOs

## What a Permission is

A `Permission` connects an agent (`User` or `Unit`) to a resource (`Unit` or `UnitIO`). The creator grants access so the agent can see a private resource. What the agent can do depends on [visibility and the operation](/development-pepeunit/mechanics/visibility).

## Granting access

1. Open a Unit you created or its IO and choose `Access`.
2. Tap `Add`.
3. Choose the agent type and find the user or Unit.

The `POST /permission` API takes `agent_uuid`, `agent_type`, `resource_uuid`, and `resource_type`. The resource creator reads grants through `GET /permission/get_resource_agents`.

## Revoking access

Tap a grant in the list to revoke it. Users can also remove grants made to them. To use `DELETE /permission/{uuid}`, specify `agent_uuid` and `resource_uuid` in the query string.

## Permissions that are always present

The creator has access to their Units and IOs. A device has access to itself and its IOs. The server resolves these rights from ownership, independently of `Permission` records.

## Permission from Link

A `Link` supplies an MQTT route and is considered by linked device queries. It is stored separately from `Permission`. A Unit token can find inputs connected to its output via `GET /unit_ios?output_uuid=...` and query linked Units by IO. Creating a link to a system input requires the input's creator.

Direct reads of a private resource follow the usual visibility rules. If a device needs direct access to someone else's private resource, grant it separately.

## Access checks on requests

| Visibility | Access |
| --- | --- |
| `Public` | Public reads |
| `Internal` | A signed-in user or Unit in this instance |
| `Private` | The creator, the Unit itself, and an agent with a grant |

The rules apply to details and search. An administrator role alone does not grant creator rights.
