# Frontend environment

`INSTANCE_URL` is the instance origin, such as `https://unit.example.com`. `make_env.py` builds it from the [settings file](/deployment/docker/deploy#settings-file). The client adds the fixed `/api/v1` path to API requests.

For web builds, the container writes the value to `instance-config.json` on startup. The same address supplies the Open Graph preview domain. For a native app, you can pass `--dart-define=INSTANCE_URL=...` at build time. The compile-time value takes precedence. If the address is unset, choose a [favorite instance](/user/network#favorite-instance) in the app.

`CLIENT_VERSION` is the build version displayed in `About`. Pass it to Flutter with `--dart-define=CLIENT_VERSION=...` at build time.
