# Roles and agents

## Roles

A role belongs to a registered user on a particular instance. Role privileges accumulate from `User` to `Admin` to `Owner`. Access to particular Units and IOs follows [visibility and permission rules](/development-pepeunit/mechanics/visibility).

### Unit Developer

The developer prepares the Git repository with [`unit.yml`](/developer/files/struct-unit-yml), documents the environment, and publishes versions. See the [Unit developer guide](/developer/alg-create-unit).

### User

A person receives the `User` role after [registering](/development-pepeunit/mechanics/authentication). Users manage their Units, IOs, links, and dashboards and edit their profile and notifications. Working with a private Repo requires valid [Git hosting credentials](/user/repo).

### Admin

An `Admin` manages account statuses and [peers](/development-pepeunit/mechanics/federation), starts repository syncs, automatic Unit updates, and API E2E tests. Administrators receive the Backend daily report when summaries are enabled. [Operations](/development-pepeunit/mechanics/operations).

### Owner

One user is the instance `Owner`. A server administrator assigns it with [`pepeunit set-owner`](/deployment/docker/deploy#registration-and-owner). The owner grants and revokes `Admin`, changes [settings](/deployment/instance-settings), reads resources, sets the instance icon, and restarts the server.

## Agents

### Bot

A request without a token is treated as `Bot`. It can register, start sign-in, read the public instance profile, federation lists, and public resources on supported endpoints.

### Unit

The `Unit` uses its `PU_AUTH_TOKEN` from [`.env`](/developer/files/struct-env-json). It fetches its own firmware, environment, topic map, and selected version, manages its [state storage](/developer/state-storage-unit), and sends state and logs. Access to other IOs follows visibility, link, and `is_rewritable_input` rules.

### Backend

This internal server agent is used for broker configuration and server calls. Its JWT is tied to the instance domain.

### Grafana and GrafanaUnitIO

`Grafana` handles user sign-in through a one-time ticket. `GrafanaUnitIO` authorizes data requests for IOs assigned to a specific visualization. [Dashboards](/user/dashboards).

## Statuses

`Active` permits account use. With `Blocked`, the Backend rejects user tokens during session validation.
