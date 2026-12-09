# Frontend environment

`INSTANCE_URL` is the public instance address. Use the server origin or the full `/api/v1/instance` profile URL. `make_env.py` derives it from the [settings file](/deployment/docker/deploy#settings-file).

Pass `INSTANCE_URL` to the published web image at runtime. An example `frontend.env` file:

```dotenv
INSTANCE_URL=https://devunit.pepeunit.com/api/v1/instance
```

Set `FRONTEND_IMAGE` to the published image name and tag, then start the container:

```sh
docker run --env-file frontend.env -p 8080:80 "$FRONTEND_IMAGE"
```

At startup the container writes the address to `instance-config.json`. The browser reads that file as it loads the client. A saved favorite takes precedence, and on first use the client selects the address from the file. The same address supplies the Open Graph preview domain. You can run the same image with different environment files.

For local preview, `make run-preview` reads the address from `.env` or the environment. Native builds and local Flutter debugging support `--dart-define=INSTANCE_URL=...`.

`CLIENT_VERSION` is the build version displayed in `About`. Pass it to Flutter with `--dart-define=CLIENT_VERSION=...` at build time.
