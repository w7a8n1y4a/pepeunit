# Contribute to Pepeunit

## Repositories

- See the [repository map](/development-pepeunit/maps) for sources and mirrors.
- The Client and Server each list development commands in `make help`.
- The current 1.8.1 API contract is in the [API reference](/development-pepeunit/mechanics/api).

## Development environment

### Client

`pubspec.yaml` defines the version, dependencies, and assets. `pubspec.lock` pins package versions. Check [`INSTANCE_URL`](/deployment/env-variables/frontend) to use your own instance.

```bash
flutter pub get
make run-dev
```

### Server

`Cargo.toml`, `Cargo.lock`, and `rust-toolchain.toml` define the build.

1. Install `protoc` and the OpenSSL headers. Debian provides `protoc` in `protobuf-compiler`.
2. Run `protoc --version` on the build host.
3. Start from the server’s `.env_example`.
4. For a fresh instance, prepare `identity.pem` with `make federation-key`. See the [Backend guide](/deployment/dependencies/backend) to reuse an existing key.

:::tip
`src/frameworks/build.rs` compiles `federation.proto` and embeds SQL from `migrations/` into the binary. Rebuild the server after changing these files.
:::

### Building for Linux ARM64 on AMD64

To target Linux ARM64 on AMD64, use `docker/arm64.Dockerfile`.

- The protobuf compiler runs on the build host. The linker and OpenSSL libraries must support the `aarch64-unknown-linux-gnu` target.
- The output image contains `/pepeunit`. Run the extracted binary on a system with glibc and OpenSSL 3.

## Tag releases in GitLab

In each project, tag a verified commit with a version such as `1.8.1`. Each tag starts a pipeline in its own project.

| Project | Preparation | Final `release` stage |
| --- | --- | --- |
| Client | In the `tag` stage, `tag:linux` and `tag:android` upload the AMD64 archive and ARM64 APK to the Package Registry. The `tag:web` job pushes the image to Docker Hub | Verifies the tag and packages, uploads or checks `SHA256SUMS`, then creates or updates the GitLab release with links to the files |
| Server | In the `build` stage, `build:image` builds the image. In the `tag` stage, `tag` pushes the AMD64 image to Docker Hub and `tag:arm64` uploads the ARM64 binary to the Package Registry | Checks that the binary exists and links it from the GitLab release |

Publication waits for all required jobs in earlier stages to succeed. If a build fails, retry the failed job on the same commit. Use a new version for a different commit. The server reuses the published ARM64 file by tag. Client packages are keyed by tag and commit SHA.

### Release runner

1. In `Settings → CI/CD → Runners`, create a [project runner](https://docs.gitlab.com/ci/runners/runners_scope/) tagged `shell-main-pc`. Disable `Run untagged jobs`, enable `Protected`, and protect version tags in both projects. Assign the runner only to trusted projects.
2. On Linux AMD64, [register the runner](https://docs.gitlab.com/runner/register/) with `gitlab-runner register`. Enter the GitLab instance URL, the runner authentication token and the `shell` executor. The server's `build:image` job needs a separate runner tagged `shell-build-runer`.
3. Check that the service account can use Docker, Git, Bash, curl, jq, flock and sha256sum. Run `docker login` as that account to publish to Docker Hub. Access to the system Docker daemon grants [root-level privileges](https://docs.docker.com/engine/install/linux-postinstall/).
4. Verify that protected client jobs can access `CI_ACCESS_TOKEN` and the Android signing key. GitLab supplies `CI_JOB_TOKEN` for the lifetime of each server job.

## Bundled documentation

1. Create articles at identical paths in `docs/ru` and `docs/en`. Start with one level-one heading and match the sequence of heading levels across translations.
2. Add one link per language in `sidebar.json` without the `.md` extension. Register any new asset directory in `pubspec.yaml`.
3. Check section links in articles and tooltips. Use the action ID from `lib/library/screen_tree.dart` for screen actions. Shared tips use `common.<action>.md`.
4. Run `make test T=test/library_test.dart`. Check search by parameter name and follow a link back to the original article.

## Checks before committing

| Repository | Checks |
| --- | --- |
| Server | `make lint`, `make test-module`, and [integration and API E2E tests](/development-pepeunit/tests/integration-test) for storage or API work |
| Client | `flutter analyze` and `flutter test`. For bundled documentation run `flutter test test/library_test.dart` |
| Deploy | `bash make_env.sh` with a copy of the example settings file and `docker compose config --quiet` |

### Running the server locally

Use the server Rust version from `rust-toolchain.toml`. Configure test infrastructure and the [environment](/deployment/env-variables/backend) first.

1. Fetch dependencies with `make install`.
2. Run `make build` to create `bin/pepeunit`.
3. Start the server on port 5000 with `make start`.

To select a different port when running the executable directly, use `bin/pepeunit serve --port 5291`.

## Changes that go together

| Change | Related work |
| --- | --- |
| Client route or action | A tree row in `lib/library/screen_tree.dart` and tooltips in `tooltip/ru` and `tooltip/en` |
| Article | Matching articles and sidebar entries in `docs/ru/sidebar.json` and `docs/en/sidebar.json` |
| REST or error code | Server OpenAPI, client requests, and localized error messages |
| Settings field | [Settings reference](/deployment/instance-settings), client settings, and relevant tests |
| Database migration | `make migration-create NAME=example DB=postgres`. Use `postgres`, `clickhouse`, or `both`. SQL migrations live in `migrations/` |

- Use `make migration-upgrade` to update the test database schema.
- This client supports servers 1.6.x, 1.7.x and 1.8.x. Check the `backendCompatible` window in `lib/api/backend_version.dart` when changing REST behavior.

## TBD

Trunk-based development. Development uses the `master` trunk, short-lived branches, and review.

Instance-specific rollouts use `pu_ff_*` flags in [instance settings](/deployment/instance-settings).

## Commit message convention

Write a short English subject with a change type and scope.

- `fix(firmware): preserve UnitIO IDs`
- `docs(api): describe resource history`
