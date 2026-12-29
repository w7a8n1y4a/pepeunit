# Rust

[Rust SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client/-/blob/master/README.md) использует Tokio и системные сертификаты.

- Для версии 1.6.0 нужен Rust 1.89 или новее.
- В Linux для сборки с системным TLS установите заголовки OpenSSL и `pkg-config`.

## Запуск

1. В корне репозитория SDK сохраните `.env` отдельного [тестового аппарата](/developer/libraries/framework).
2. Выполните `cargo run --example basic`. [Пример basic.rs](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_rust_client/-/blob/master/examples/basic.rs) работает со счётчиком, связями и хранилищем.

Для своей программы добавьте в `Cargo.toml` следующие зависимости.

```toml
[dependencies]
pepeunit-client = "1.6.0"
tokio = { version = "1", features = ["macros", "rt-multi-thread"] }
```

Отправьте число 42 на выход и запустите цикл отправки состояния.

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

## Работа с клиентом

**Обработчики**

- До подключения зарегистрируйте `set_mqtt_input_handler`. Сопоставьте адрес с именем через `client.io_topics().input_name(&message.topic)`.
- Для периодической публикации используйте `set_output_handler`.
- Освобождайте блокировки до `.await`.

**Транспорт**

- Клиент читает карту через REST при включённом MQTT.
- Встроенный транспорт ограничивает каждый файл настроек и карты 4 МиБ, пакет MQTT — 1 МиБ.
- На порту 8883 MQTT по умолчанию использует TLS.

**Настройки и остановка**

- Для прикладных настроек используйте `client.settings().get("DELAY_PUB_MSG")` и `set_settings_update_handler`.
- Для завершения цикла вызовите `stop_main_cycle()`, затем отключите клиент.

### Перезапуск после установки

- В режиме `RestartMode::Exec` новая программа запускается после установки.
- В режиме `NoRestart` перезапуск организует приложение или супервизор.

Подтвердите установку по тегу работающей программы в `state`.

[AGENTS.md для Unit](/developer/unit/AGENTS) · [Пример приложения mp4_streaming](https://git.pepemoss.com/pepe/pepeunit/units/rust/mp4_streaming).
