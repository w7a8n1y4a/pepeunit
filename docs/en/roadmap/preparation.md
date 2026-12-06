# 1.6.0 release preparation

## Backend

1. Deliver program updates through release assets containing binaries or archives.
2. Store GitHub and GitLab tags, release assets, and their `unit.yml` files in PostgreSQL.
3. Group platform examples by family in `dictionary.yml` and accept custom identifiers in `search.platforms` using a shared format.
4. Add an `upload` section to `unit.yml` for future loaders to choose an asset for a board.
5. Add shared rate limiting for REST, MQTT, and other traffic.
6. Export MQTT metrics to Prometheus for a dashboard of load and latency.
7. Move logging into DataPipe.
8. Move the basic buttons into the client's Hotkey Donut feature.

## Client

1. Migrate Hotkey Donut features into the client.
2. Support background operation on desktop.
3. Add agent instructions for creating a Unit or client library.
4. Clarify search and result dialogs.

## Deployment

1. Build ARM64 and AMD64 binaries in the server tag job and publish the AMD64 image to Docker Hub.
2. Provide a lightweight ESP-IDF development container.
3. Fix GitLab HTTP access.

## Units

1. Migrate Python Units to Rust.
2. Migrate interpreted Units to compiled builds.

## Project dependencies

1. Evaluate moving Grafana visualizations into the client and server, with an Infinity dashboard that hosts multiple dashboards.
2. Review which containers the project needs.
