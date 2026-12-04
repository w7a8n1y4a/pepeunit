# Модульные тесты Backend

Сценарии Rust в `src/tests/unit` проверяют логику сервера и формат данных. Для прогона не нужны контейнеры с базами, Redis и брокером.

## Запуск

В каталоге `pepeunit_server` используйте версию Rust из `rust-toolchain.toml`.

```bash
make test-module
cargo test --locked
```

Первая команда запускает модульные сценарии через `pepeunit test-module`. Вторая запускает проверки Rust через Cargo. Для проверки форматирования и Clippy выполните `make lint`.

## Что проверяется

Наборы покрывают окружение прошивки, типы манифеста и ошибки, обработку MQTT, политики DataPipe, буфер записи и федерацию. [Тесты с инфраструктурой](/development-pepeunit/tests/integration-test) проверяют базы, API и интеграции.
