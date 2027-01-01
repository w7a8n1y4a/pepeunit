# About Pepeunit

![Pepeunit, a federated IoT platform](https://pepeunit.com/images/pepeunit-og.jpg)

Pepeunit is an open-source, federated platform for deploying and managing software on devices and servers. Register a Git repository, create a Unit from it, and use the app to configure, update, and monitor that Unit.

For example, you can bring a moisture sensor and an irrigation controller online, track moisture on a dashboard, and connect the sensor's output to the controller's input in the app.

## How it works

- An **instance** is a Pepeunit server. It stores settings, receives messages from units, and serves the API. You manage an instance from the [web or native app](/user/library) and sign in with your [account’s private key](/user/account).
- A **Repo** is a [GitHub or GitLab repository](/user/repo) registered with Pepeunit. Its [`unit.yml`](/developer/files/struct-unit-yml) manifest describes the program's settings and the values it sends and receives.
- A **Unit** is a copy of a program from a Repo with its own version and settings. You can [create multiple Units](/user/unit/create-unit) from one Repo and run them on different devices or servers.

## What you can do

- **Manage units remotely.** View state and logs, send commands, choose a version manually, or configure [automatic updates from Git releases](/development-pepeunit/mechanics/update-system).
- **Connect units.** [Connect one Unit’s output to another Unit’s input](/user/unit/io) over MQTT without editing either program.
- **Work with telemetry.** Configure [DataPipe](/user/datapipe/datapipe) to collect and process values. You can [generate a dashboard from a Unit's manifest](/user/dashboards), combine tiles from several devices, and receive [alerts](/user/alerts) when a rule matches.
- **Run your own server.** [Deploy an instance with Docker Compose](/deployment/docker/deploy) and link it to other instances through [federation](/development-pepeunit/mechanics/federation) if needed.

## Where to start

1. [Open the demo](https://pepeunit.com) or [install the app](/user/library#about).
2. Follow [Getting started](/user/start) to generate a key, sign in to an instance, and launch your first Unit.
3. Use the [Unit development guide](/developer/alg-create-unit) for your own program or the [deployment guide](/deployment/docker/deploy) for your own instance.

The [repository map](/development-pepeunit/maps) links to the client, server, deployment configuration, and example Units.

## From a sensor to a controller

For two garden beds with identical sensors, register the sensor software once and create two Units from the same Repo. Each Unit gets its own ID, token, and settings.

| Goal | Where to start |
| --- | --- |
| Set a moisture threshold | Declare the parameter in [`unit.yml`](/developer/files/struct-unit-yml) and set its value in the Unit's [`.env`](/developer/files/struct-env-json) |
| See the first reading | Start the Unit and open its [output](/user/unit/io). Configure [DataPipe](/user/datapipe/datapipe) to keep a history |
| Send readings to a controller | In [Links](/user/links), connect the sensor output to a compatible controller input. The controller software decides when to water the plants |
| Use a controller on a peer | Choose a trusted instance in [Federation](/user/network) and agree on an external link with the other Unit's owner |

## What you need

- **To read the documentation** or open the About screen, you can continue as a guest.
- **To manage devices**, create a key or sign in with an existing one. Keep a backup of your private key in a safe place.
- **To try the platform**, use an existing instance. To run your own server, start with [Compose setup](/deployment/docker/deploy).

## What does it cost to run a Unit?

Each instance owner decides whether to enable billing. Compare the price of 3,600 messages, one GB of storage for an hour and the daily bonus in the [federation table](/user/network). On a metered instance, you can restrict spending to bonuses and set a daily cap. Open [Balance](/user/account#balance) to estimate your usage and check actual charges.

[How charges are calculated](/development-pepeunit/mechanics/billing) · [How to set prices](/deployment/instance-settings#limits-and-billing)

**Compatibility.** Client 1.8.1 supports servers in the 1.6.x, 1.7.x and 1.8.x series. Links over gRPC require federation support on both instances, available since 1.7. Billing is available from 1.8. Actions depend on the selected instance, your role and enabled features.
