# Frontend

## Frontend stack

The Pepeunit client uses the [Backend REST API](/deployment/dependencies/backend). Users can open [DataPipe dashboards](/user/dashboards) in the client.

## Frontend service

The `frontend` container serves the Flutter web build on port 80 inside Docker. The client supports servers 1.6.x, 1.7.x and 1.8.x. [Billing](/deployment/instance-settings#limits-and-billing) requires a server that supports the 1.8 billing API.

- To start from source, run `flutter run` in `pepeunit`.
- Native builds for Linux, macOS, Windows, Android, and iOS use the same screens. App links are in `About`.

### How the client locates its instance

On the web, the container generates `instance-config.json` from [`INSTANCE_URL`](/deployment/env-variables/frontend). You can change the address in `Federation`. For native builds, `INSTANCE_URL` can be set at build time.

1. Before sign-in, users can access the account, documentation and About. The other navigation items and instance selector remain visible but disabled.
2. After loading a key, users choose a favorite or use the configured address.
3. The client establishes a session first. In versions 1.7 and 1.8 it then requests `/api/v1/instance`, error codes and icons with the user token.

### Updating the web client

Opening or reloading the page fetches the current HTML and bootstrap script. The client image gives the application code, asset bundle, and CanvasKit separate URLs based on their content hashes. The browser reuses its cache for parts whose URLs stay the same.

#### If the address still points to the old instance

1. If the client contacts an old address after an update, check `/instance-config.json` and the favorite instance in the app.
2. Compare the client version in About with the server version on the instance card.
