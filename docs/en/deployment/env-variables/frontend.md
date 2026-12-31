# Frontend environment

`INSTANCE_URL` optionally selects an initial instance. Use the public server origin or the full `/api/v1/instance` profile URL.

For a standard deployment, `make_env.sh` derives the address from the settings file. [Deployment settings](/deployment/docker/deploy#settings-file).

## Standalone web container

For a standalone web container, create `frontend.env` containing only the public address. Keep the stack `.env` private because it contains server secrets.

```dotenv
INSTANCE_URL=https://unit.example.com
```

Set `FRONTEND_IMAGE` to the published image name and tag, then pass the file when starting the container.

```sh
FRONTEND_IMAGE=w7a8n1y4a/pepeunit-client:1.8.0
docker run --env-file frontend.env -p 127.0.0.1:8080:80 "$FRONTEND_IMAGE"
```

At startup the container writes `instance-config.json` for the browser and sets the Open Graph preview domain when supplied.

- The app connects to the configured instance once you load or generate a key.
- A saved favorite takes precedence.
- If the address is empty or omitted, choose an instance in `Federation`.

## Checking the address

1. For the example above, open `http://127.0.0.1:8080/instance-config.json` and check `instanceUrl`. For the full stack use the same path on the instance domain.
2. Omit credentials, query parameters and fragments from the URL.
3. If `PU_DOMAIN` or `PU_SECURE` changes, regenerate the settings, run `docker compose up -d` and reload the page.

## Source and native builds

`make run-dev`, `make run-preview`, and the native build targets read `INSTANCE_URL` from the client directory's `.env`. To override it for one command, use `make run-dev INSTANCE_URL=https://instance.example` or set the variable in the environment.

- Android and iOS take the supplied address when built.
- `windows/build.ps1` also accepts an explicit `-InstanceUrl`.

On Linux, macOS and Windows the desktop client checks these sources in order.

1. `INSTANCE_URL` in the process environment.
2. A `.env` file beside the executable or the `.app` bundle on macOS.
3. The fallback address supplied at build time, if any.

`CLIENT_VERSION` is the build version displayed in `About`. Pass it to Flutter with `--dart-define=CLIENT_VERSION=...` at build time.
