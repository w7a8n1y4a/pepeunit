# Backend unit tests

Rust cases in `src/tests/unit` exercise server logic and data formats. They run without database, Redis, or broker containers.

## Running

In `pepeunit_server`, use the Rust toolchain from `rust-toolchain.toml`.

```bash
make test-module
cargo test --locked
```

The first command runs module cases through `pepeunit test-module`. The second runs the Rust test harness through Cargo. Use `make lint` for formatting and Clippy checks.

## What is checked

The suites cover firmware environment, manifest types and errors, MQTT processing, DataPipe policies, buffered writes, and federation. [Tests with infrastructure](/development-pepeunit/tests/integration-test) exercise databases, API, and integrations.
