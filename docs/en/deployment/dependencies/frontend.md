# Frontend

## Frontend stack

The Pepeunit client uses the [Backend REST API](/deployment/dependencies/backend). Users can open [DataPipe dashboards](/user/dashboards) in the client.

## Frontend service

The `frontend` container serves the Flutter web build on port 80 inside Docker. To start from source, run `flutter run` in `pepeunit`. The client supports server 1.6.x. Native builds for Linux, macOS, Windows, Android, and iOS use the same screens. App links are in `About`.

### How the client locates its instance

On the web, the container generates `instance-config.json` from [`INSTANCE_URL`](/deployment/env-variables/frontend). The address can be changed through `Network`. For native builds, `INSTANCE_URL` can be set at build time.

### Updating the web client

Opening or reloading the page fetches the current HTML and bootstrap script. The client image gives the application code, asset bundle, and CanvasKit separate URLs based on their content hashes. The browser reuses its cache for parts whose URLs stay the same.
