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
