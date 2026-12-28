# Вклад в Pepeunit

## Репозитории

Основные исходники и зеркала перечислены на [карте репозиториев](/development-pepeunit/maps). В Client и Server команды разработки перечисляет `make help`. Рабочий контракт API 1.7 доступен в [справочнике API](/development-pepeunit/mechanics/api).

## Что запускать перед коммитом

| Репозиторий | Проверки |
| --- | --- |
| Server | `make lint`, `make test-module`, для работы с базами и API [интеграционные тесты и API E2E](/development-pepeunit/tests/integration-test) |
| Client | `flutter analyze` и `flutter test`. Для встроенной документации `flutter test test/library_test.dart` |
| Deploy | `bash make_env.sh` на копии файла примера и `docker compose config --quiet` |

Сервер использует Rust из `rust-toolchain.toml`. Для локальной работы `make install` загружает зависимости, `make build` создаёт `bin/pepeunit`, а `make start` запускает сервер на порту 5000. Сначала настройте тестовую инфраструктуру и [окружение](/deployment/env-variables/backend).

Чтобы при запуске бинарника выбрать другой порт, используйте `bin/pepeunit serve --port 5291`.

## Что менять вместе с кодом

| Изменение | Сопутствующая правка |
| --- | --- |
| Маршрут или сота клиента | Строка дерева `lib/library/screen_tree.dart` и подсказки в `tooltip/ru` и `tooltip/en` |
| Статья | Одноимённые статьи и строки в `docs/ru/sidebar.json` и `docs/en/sidebar.json` |
| REST или код ошибки | OpenAPI сервера, вызовы и локализованные тексты клиента |
| Поле настроек | [Справочник настроек](/deployment/instance-settings), настройки клиента и соответствующие тесты |
| Миграция баз | `make migration-create NAME=example DB=postgres`. Допустимы `postgres`, `clickhouse`, `both`. SQL-миграции лежат в `migrations/` |

Для обновления схемы тестовой базы используйте `make migration-upgrade`. Клиент этой версии поддерживает серверы 1.6.x и 1.7.x. Сверяйте окно `backendCompatible` в `lib/api/backend_version.dart` при изменениях REST.

## TBD

Работа идёт в основной ветке `master` через короткоживущие ветки и ревью. Где нужна возможность включать функцию отдельно для инстанса, используются флаги `pu_ff_*` в [настройках](/deployment/instance-settings).

## Соглашение об именовании коммитов

Используйте краткие английские заголовки с типом и областью изменения, например `fix(firmware): preserve UnitIO IDs` или `docs(api): describe resource history`.
