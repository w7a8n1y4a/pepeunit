# Frontend environment

`INSTANCE_URL` is the full instance profile URL, such as `https://unit.example.com/pepeunit/api/v1/instances/current`. `make_env.py` builds it from the [settings file](/deployment/docker/deploy#settings-file).

For web builds, the container writes the value to `instance-config.json` on startup. The same address supplies the Open Graph preview domain. For a native app, you can pass `--dart-define=INSTANCE_URL=...` at build time. The compile-time value takes precedence. If the address is unset, choose a [favorite instance](/user/network#favorite-instance) in the app.

`CLIENT_VERSION` is the build version displayed in `About`. The [Compose 1.6 example](/deployment/docker/deploy#compose-file-for-16) passes it as an image build argument.
