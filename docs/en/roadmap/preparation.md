# 1.6.0 release preparation

## Backend

1. Review API endpoint permissions and caching, especially for dashboards.
2. Review the end-to-end flow of data from a Unit.
3. Review MQTT broker security, including its resilience to connection floods.
4. Review authentication and authorization end to end.

## Client

1. Add `AGENTS.md` guides to the documentation for creating Units and developing the client library.

## Units

1. Create repositories for ESP8266 and ESP32 development containers, including scripts and Dockerfiles.
2. Migrate Python Units to Rust.
3. Move all non-compiled Units to compiled builds.
