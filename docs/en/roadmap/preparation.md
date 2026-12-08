# 1.6.0 release preparation

## Client

1. Add `AGENTS.md` guides to the documentation for creating Units and client libraries.
2. Make search and result dialogs easier to understand.

## DevOps

2. Create a shared ESP-IDF development container, preferably lightweight.

## Units

1. Migrate Python Units to Rust.
2. Move all non-compiled Units to compiled builds.

## Project dependencies

1. Evaluate moving Grafana visualizations into the client and server to simplify the user workflow. Explore an Infinity dashboard that hosts multiple dashboards within the client.
2. Reassess the need for each container. The project currently uses too many.

## Security

1. Review MQTT broker security, including its resilience to connection floods.
2. Review the authorization mechanism as a whole.
