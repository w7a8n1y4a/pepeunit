# About Pepeunit

Pepeunit is an open-source platform for managing devices and programs from Git repositories. For example, you can bring a moisture sensor and an irrigation controller online, chart the moisture readings, and wire the sensor output to the controller input in the app.

## How it works

- An **instance** is a Pepeunit server. It stores settings, receives messages from units, and serves the API. You manage an instance from the [web or native app](/user/library) and sign in with your [account’s private key](/user/account).
- A **Repo** is a [GitHub or GitLab repository](/user/repo) registered with Pepeunit. It contains the program and a [`unit.yml`](/developer/files/struct-unit-yml) manifest that describes it.
- A **Unit** is a copy of a program from a Repo with its own version and settings. You can [create multiple Units](/user/unit/create-unit) from one Repo and run them on different devices or servers.

## What you can do

- **Manage units remotely.** View state and logs, send commands, choose a version manually, or configure [automatic updates from Git releases](/development-pepeunit/mechanics/update-system).
- **Connect units.** [Connect one Unit’s output to another Unit’s input](/user/unit/io) over MQTT without editing either program.
- **Work with telemetry.** Configure [DataPipe](/user/datapipe/datapipe) to collect and process values, [chart them on a dashboard](/user/dashboards), and receive [alerts](/user/alerts) when a rule matches.
- **Run your own server.** [Deploy an instance with Docker Compose](/deployment/docker/deploy) and link it to other instances through [federation](/development-pepeunit/mechanics/federation) if needed.

## Where to start

- [Open the demo](https://pepeunit.com) and follow [Getting started](/user/start) to choose an instance and launch your first Unit.
- Follow [Developing with an agent](/developer/alg-create-unit) to create a Unit or a client library for your platform.
- The [repository map](/development-pepeunit/maps) links to the client, server, and deployment source code.
