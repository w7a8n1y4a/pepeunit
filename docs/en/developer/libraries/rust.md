# Rust

The [Rust SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client/-/blob/master/README.md) uses Tokio and the system trust store.

- Version 1.6.0 requires Rust 1.89 or later.
- On Linux, install the OpenSSL headers and `pkg-config` for native TLS.

## Getting started

1. Save a dedicated [test Unit's](/developer/libraries/framework) `.env` at the SDK repository root.
2. Run `cargo run --example basic`. The [basic.rs example](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client/-/blob/master/examples/basic.rs) demonstrates counters, linked inputs and storage.

For your own program add these dependencies to `Cargo.toml`.

```toml
[dependencies]
pepeunit-client = "1.6.0"
tokio = { version = "1", features = ["macros", "rt-multi-thread"] }
```

Publish the number 42 and start the state reporting loop.

```rust
use pepeunit_client::{MqttOptions, PepeunitClient};

#[tokio::main]
async fn main() -> pepeunit_client::Result<()> {
    let client = PepeunitClient::builder(".env", "log.ndjson")
        .enable_mqtt(MqttOptions::default())
        .build()?;
    client.connect().await?;
    client.publish_to_topics("output_counter", b"42".to_vec()).await?;
    client.run_main_cycle().await?;
    client.disconnect().await
}
```

## Using the client

**Handlers**

- Register `set_mqtt_input_handler` before connecting. Resolve the name with `client.io_topics().input_name(&message.topic)`.
- Use `set_output_handler` for periodic publication.
- Release locks before `.await`.

**Transport**

- Enabling MQTT also enables REST to fetch the map.
- The built-in transport limits the environment and map to 4 MiB each and MQTT packets to 1 MiB.
- MQTT uses TLS by default on port 8883.

**Settings and shutdown**

- Use `client.settings().get("DELAY_PUB_MSG")` and `set_settings_update_handler` for application settings.
- Call `stop_main_cycle()` to end the loop and then disconnect.

### Restart after installation

- `RestartMode::Exec` starts the new program after installation.
- With `NoRestart`, the application or supervisor handles the restart.

Check the running tag in `state` to confirm installation.

[AGENTS.md for Units](/developer/unit/AGENTS) · [mp4_streaming example application](https://git.pepemoss.com/pepe/pepeunit/units/rust/mp4_streaming).
