# Backend unit tests

Rust cases in `src/tests/unit` exercise server logic and data formats. They run without database, Redis, or broker containers.

## Running

In `pepeunit_server`, use the Rust toolchain from `rust-toolchain.toml`.

```bash
make test-module
cargo test --locked
```

- `make test-module` runs module cases through `pepeunit test-module`.
- `cargo test --locked` runs the Rust test harness through Cargo.
- Use `make lint` for formatting and Clippy checks.

## What is checked

The suites cover firmware environment, manifest types and errors, MQTT processing, DataPipe policies, buffered writes, and federation.

[Tests with infrastructure](/development-pepeunit/tests/integration-test) exercise databases, API, and integrations.

## Picking a test level

| Change | Where to start |
| --- | --- |
| `unit.yml` validation and `.env` generation | `src/tests/unit/firmware_environment.rs` |
| External link contracts and server exchange | `federation_links.rs` and `federation.rs` in the same directory |
| Account import, dashboards, and notification format | `account_migration.rs`, `dashboards.rs`, and `notifications.rs` |
| Value processing and write buffering | `data_pipe.rs` and `datapipe_writer.rs` |
| Cost formulas, rounding, debit order and calibration | `billing.rs` |
| Wallet binding, proof verification, RPC agreement and resuming a block scan | `ethereum.rs` and `ethereum_rpc.rs` |

### Checking a new case

1. Register the suite in `src/tests/unit/mod.rs`.
2. Look for your case name and its `PASS` or `FAIL` line in the `make test-module` report.

:::tip
Cases registered with the built-in runner may be absent from the standard `cargo test` list.
:::

For SQL, outbound HTTP, or MQTT delivery, move on to integration or API E2E tests.
