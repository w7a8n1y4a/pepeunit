# 1.6.0 release preparation

## Client

1. Complete the charts and visuals on the home page. Aim to show at least as much information as Grafana does.
2. Review API endpoint permissions and caching, especially for dashboards.
3. Review the end-to-end flow of data from a Unit.
4. Add `AGENTS.md` guides to the documentation for creating Units and client libraries.

## Units

1. Create repositories for ESP8266 and ESP32 development containers, including scripts and Dockerfiles.
2. Migrate Python Units to Rust.
3. Move all non-compiled Units to compiled builds.

## Security

1. Review MQTT broker security, including its resilience to connection floods.
2. Review the authorization mechanism as a whole.
