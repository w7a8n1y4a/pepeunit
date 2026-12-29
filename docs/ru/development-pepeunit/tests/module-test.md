# Модульные тесты Backend

Сценарии Rust в `src/tests/unit` проверяют логику сервера и формат данных. Для прогона не нужны контейнеры с базами, Redis и брокером.

## Запуск

Работайте из корня `pepeunit_server`. Используйте версию Rust из `rust-toolchain.toml`.

```bash
make test-module
cargo test --locked
```

- `make test-module` запускает модульные сценарии через `pepeunit test-module`.
- `cargo test --locked` запускает проверки Rust через Cargo.
- Для проверки форматирования и Clippy выполните `make lint`.

## Что проверяется

Наборы покрывают окружение прошивки, типы манифеста и ошибки, обработку MQTT, политики DataPipe, буфер записи и федерацию.

[Тесты с инфраструктурой](/development-pepeunit/tests/integration-test) проверяют базы, API и интеграции.

## Как выбрать уровень проверки

| Что меняется | Где начать |
| --- | --- |
| Проверка `unit.yml` и сборка `.env` | `src/tests/unit/firmware_environment.rs` |
| Контракты внешних связей и обмен между серверами | `federation_links.rs` и `federation.rs` в той же папке |
| Импорт аккаунта, панели, формат уведомлений | `account_migration.rs`, `dashboards.rs` и `notifications.rs` |
| Правила обработки и буферизация значений | `data_pipe.rs` и `datapipe_writer.rs` |

### Проверка нового сценария

1. Зарегистрируйте набор в `src/tests/unit/mod.rs`.
2. В отчёте `make test-module` найдите имя нового случая и строку `PASS` или `FAIL`.

:::tip
Сценарии, которые читает встроенный исполнитель, могут отсутствовать в списке стандартного `cargo test`.
:::

Для проверки SQL, отправки HTTP и доставки MQTT переходите к следующему уровню.
