# 1.6.0 release preparation

## Client

1. Complete the charts and visuals on the home page. Aim to show at least as much information as Grafana does.
2. Complete the charts and visuals for dashboards.
3. Clarify dashboard permissions for owners, admins, and users.
4. Review the end-to-end flow of data from a Unit.
5. Add `AGENTS.md` guides to the documentation for creating Units and client libraries.

## Units

1. Create repositories for ESP8266 and ESP32 development containers, including scripts and Dockerfiles.
2. Migrate Python Units to Rust.
3. Move all non-compiled Units to compiled builds.

## Project dependencies

1. Assess which data from the containers is needed for metrics.

## Security

1. Review MQTT broker security, including its resilience to connection floods.
2. Review the authorization mechanism as a whole.
