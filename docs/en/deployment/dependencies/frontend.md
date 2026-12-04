# Frontend

## Frontend stack

The Pepeunit client uses the [Backend REST API](/deployment/dependencies/backend). [Grafana](/deployment/dependencies/grafana) displays IO dashboards and charts at the separate `/grafana/` path.

## Frontend service

The `frontend` container serves the Flutter web build on port 80 inside Docker. The [1.6 deployment guide](/deployment/docker/deploy) builds it from source and publishes it through the shared Nginx proxy. The client supports server 1.6.x. Native builds for Linux, macOS, Windows, Android, and iOS use the same screens. App links are in `Library` → `About`.

### How the client locates its instance

On the web, the container generates `instance-config.json` from [`INSTANCE_URL`](/deployment/env-variables/frontend). The address can be changed through `Network`. For native builds, `INSTANCE_URL` can be set at build time.
