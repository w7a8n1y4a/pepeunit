# Frontend environment

`INSTANCE_URL` optionally selects an initial instance. Use the public server origin or the full `/api/v1/instance` profile URL. For a standard deployment, `make_env.sh` derives the address from the settings file. [Deployment settings](/deployment/docker/deploy#settings-file).

To select an initial instance for the published web image, set the address in `.env`.

```dotenv
INSTANCE_URL=https://instance.example/api/v1/instance
```

Set `FRONTEND_IMAGE` to the published image name and tag, then pass the file when starting the container.

```sh
docker run --env-file .env -p 8080:80 "$FRONTEND_IMAGE"
```

At startup the container writes `instance-config.json` for the browser and sets the Open Graph preview domain when supplied. The app connects to the configured instance once you load or generate a key. A saved favorite takes precedence. If the address is empty or omitted, choose an instance in `Federation`.

`make run-dev`, `make run-preview`, and the native build targets read `INSTANCE_URL` from the client directory's `.env`. To override it for one command, use `make run-dev INSTANCE_URL=https://instance.example` or set the variable in the environment. Android and iOS take the supplied address when built. `windows/build.ps1` also accepts an explicit `-InstanceUrl`.

On Linux, macOS, and Windows, the desktop client first reads `INSTANCE_URL` from the process environment, then from a `.env` file beside the executable or beside the `.app` on macOS. A configured build address is the fallback.

`CLIENT_VERSION` is the build version displayed in `About`. Pass it to Flutter with `--dart-define=CLIENT_VERSION=...` at build time.
