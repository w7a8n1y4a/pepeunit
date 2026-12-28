# Contribute to Pepeunit

## Repositories

See the [repository map](/development-pepeunit/maps) for sources and mirrors. The Client and Server each list development commands in `make help`. The current 1.7 API contract is in the [API reference](/development-pepeunit/mechanics/api).

## Checks before committing

| Repository | Checks |
| --- | --- |
| Server | `make lint`, `make test-module`, and [integration and API E2E tests](/development-pepeunit/tests/integration-test) for storage or API work |
| Client | `flutter analyze` and `flutter test`. For bundled documentation run `flutter test test/library_test.dart` |
| Deploy | `bash make_env.sh` with a copy of the example settings file and `docker compose config --quiet` |

Use the server Rust version from `rust-toolchain.toml`. For local development, `make install` fetches dependencies, `make build` creates `bin/pepeunit`, and `make start` runs the server on port 5000. Configure test infrastructure and the [environment](/deployment/env-variables/backend) first.

To select a different port when running the executable directly, use `bin/pepeunit serve --port 5291`.

## Changes that go together

| Change | Related work |
| --- | --- |
| Client route or cell | A tree row in `lib/library/screen_tree.dart` and tooltips in `tooltip/ru` and `tooltip/en` |
| Article | Matching articles and sidebar entries in `docs/ru/sidebar.json` and `docs/en/sidebar.json` |
| REST or error code | Server OpenAPI, client requests, and localized error messages |
| Settings field | [Settings reference](/deployment/instance-settings), client settings, and relevant tests |
| Database migration | `make migration-create NAME=example DB=postgres`. Use `postgres`, `clickhouse`, or `both`. SQL migrations live in `migrations/` |

Use `make migration-upgrade` to update the test database schema. This client supports servers 1.6.x and 1.7.x. Check the `backendCompatible` window in `lib/api/backend_version.dart` when changing REST behavior.

## TBD

Development uses the `master` trunk, short-lived branches, and review. Instance-specific rollouts use `pu_ff_*` flags in [instance settings](/deployment/instance-settings).

## Commit message convention

Write a short English subject with a change type and scope, such as `fix(firmware): preserve UnitIO IDs` or `docs(api): describe resource history`.
