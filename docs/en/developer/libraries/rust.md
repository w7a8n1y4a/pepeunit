# Rust

The asynchronous client requires Rust 1.89 or later and runs on Tokio. Building with native TLS requires OpenSSL development headers and `pkg-config` on Linux.

## Installation

Add the revision that supports the 1.6 protocol to `Cargo.toml`.

```toml
[dependencies]
pepeunit-client = { git = "https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client.git", rev = "6b6bd809855da61d58c95539da4d941f9a3313ef" }
tokio = { version = "1", features = ["macros", "rt-multi-thread"] }
```

## Example

Save the created Unit's `.env` from **Control → Unit files** in the working directory. The library fetches the MQTT topic map on connect. `EnvTopicsOnly` reloads the environment and topics after installing an archive while keeping the process running. Choose the appropriate `RestartMode` or set an update handler for other behavior.

```rust
use pepeunit_client::{MqttOptions, PepeunitClient, RestartMode};

#[tokio::main]
async fn main() -> pepeunit_client::Result<()> {
    let unit = PepeunitClient::builder(".env", "log.ndjson")
        .enable_mqtt(MqttOptions::default())
        .restart_mode(RestartMode::EnvTopicsOnly)
        .build()?;
    unit.set_mqtt_input_handler(|unit, message| async move {
        if let Some(name) = unit.io_topics().input_name(&message.topic) {
            unit.logger().info(format!("Received {name}")).await?;
        }
        Ok(())
    })?;
    unit.connect().await?;
    unit.run_main_cycle().await?;
    unit.disconnect().await
}
```

`publish_to_topics` takes the output name and the payload to send. See `examples/basic.rs` for the full counter example. [Rust SDK source](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client)
