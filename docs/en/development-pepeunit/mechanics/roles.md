# Roles and agents

## Roles

A role belongs to a registered user on a particular instance. Role privileges accumulate from `User` to `Admin` to `Owner`.

Access to particular Units and IOs follows [visibility and permission rules](/development-pepeunit/mechanics/visibility).

### Unit Developer

A developer can have any of the three roles in the table below. The API has no dedicated `Unit Developer` role.

The developer prepares the Git repository with [`unit.yml`](/developer/files/struct-unit-yml), documents the environment, and publishes versions.

See the [Unit developer guide](/developer/alg-create-unit).

### User

A person receives the `User` role after [registering](/development-pepeunit/mechanics/authentication).

- Users manage their Units, IOs, links and dashboards.
- They edit their profiles and choose notification preferences.
- On a metered instance, users can check [their balance](/user/account#balance), set a cap, authorize spending from the main balance and link a wallet.
- Working with a private Repo requires valid [Git hosting credentials](/user/repo).

### Admin

In addition to the actions available to users, an `Admin` can do the following.

- Review [instance transactions](/user/network#limits-and-billing).
- Review [calibration](/deployment/instance-settings#calibration) history and individual steps.
- Change user statuses.
- Add [peers](/development-pepeunit/mechanics/federation) and start peer scans.
- Start a sync of all repositories and trigger updates for Units in automatic mode.

With summaries enabled, admins receive an error report for days with server errors. See [operations and notifications](/development-pepeunit/mechanics/operations).

### Owner

One user is the instance `Owner`. For a Docker deployment, an operator with access to the `backend` container runs [`pepeunit set-owner`](/deployment/docker/deploy#registration-and-owner) to assign the role.

- The owner grants and revokes the `Admin` role.
- The owner also changes [settings](/deployment/instance-settings), reviews resource usage and sets the instance icon.
- The owner configures [limits and billing](/deployment/instance-settings#limits-and-billing), starts calibration, grants and deducts bonuses and sends announcements to active users.
- The owner can restart the server.

Only the owner confirms peer trust and starts [API E2E](/development-pepeunit/tests/integration-test) from the interface.

Assigning a role on one instance does not change the same key's permissions elsewhere.

### Examples of role checks

| Minimum role | Example | Restriction |
| --- | --- | --- |
| `User` | Edit your profile, create a Unit or a dashboard | Only its creator can edit a Unit |
| `Admin` | Start `POST /peers/scan` | Changing trust requires `Owner` |
| `Owner` | Start `POST /maintenance/test-runs` | Managing an instance does not transfer ownership of another user's Units |

## Agents

The agent type identifies the API caller. For user requests, the server also checks the user’s role on this instance.

### Bot

Before [signing in](/development-pepeunit/mechanics/authentication), the client makes these requests.

1. On first registration, send the public key through `POST /users`.
2. Request a challenge to sign through `POST /auth/challenge`.
3. Obtain a user token through `POST /auth/token`.

Reading instance details and the peer list requires a user token.

### Unit

The `Unit` uses its `PU_AUTH_TOKEN` from [`.env`](/developer/files/struct-env-json).

- The Unit fetches its own firmware, environment, MQTT topic map and selected version.
- It manages its [state storage](/developer/state-storage-unit) and sends state and logs.
- In 1.8, `is_rewritable_input` permits the Unit to write its own custom input over REST.

A link between Units forwards messages in the agreed direction.

### Backend

This internal server agent is used for broker configuration and server calls. Its JWT is tied to the instance domain.

## Statuses

| Status | Effect during session validation |
| --- | --- |
| `Active` | The user can access the account |
| `Blocked` | The backend rejects the user token |
