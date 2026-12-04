# Rust

Асинхронный клиент для Rust 1.89 и новее работает в Tokio. Для сборки на Linux с системным TLS нужны заголовки OpenSSL и `pkg-config`.

## Установка

Добавьте в `Cargo.toml` ревизию с поддержкой протокола 1.6.

```toml
[dependencies]
pepeunit-client = { git = "https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client.git", rev = "6b6bd809855da61d58c95539da4d941f9a3313ef" }
tokio = { version = "1", features = ["macros", "rt-multi-thread"] }
```

## Пример

Сохраните `.env` из архива созданного Unit в рабочую папку. Библиотека загрузит карту MQTT при подключении. Режим `EnvTopicsOnly` после установки архива перечитывает окружение и топики, оставляя процесс запущенным. Для другого поведения укажите подходящий `RestartMode` или обработчик обновления.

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

`publish_to_topics` принимает имя выхода и данные для отправки. Полный пример с двумя счётчиками находится в `examples/basic.rs`. [Исходники Rust SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client)
