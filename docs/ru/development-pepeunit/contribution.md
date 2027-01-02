# Вклад в Pepeunit

## Репозитории

- Основные исходники и зеркала перечислены на [карте репозиториев](/development-pepeunit/maps).
- В Client и Server команды разработки перечисляет `make help`.
- Рабочий контракт API 1.8.1 доступен в [справочнике API](/development-pepeunit/mechanics/api).

## Рабочее окружение

### Клиент

`pubspec.yaml` задаёт версию, зависимости и ресурсы, `pubspec.lock` фиксирует версии пакетов. Для запуска на своём инстансе проверьте [`INSTANCE_URL`](/deployment/env-variables/frontend).

```bash
flutter pub get
make run-dev
```

### Сервер

`Cargo.toml`, `Cargo.lock` и `rust-toolchain.toml` задают сборку.

1. Установите `protoc` и заголовки OpenSSL. В Debian компилятор поставляет пакет `protobuf-compiler`.
2. Проверьте `protoc --version` на машине сборки.
3. Начните настройку с `.env_example` сервера.
4. Для нового инстанса подготовьте `identity.pem` командой `make federation-key`. Подключение существующего ключа описано в [инструкции Backend](/deployment/dependencies/backend).

:::tip
`src/frameworks/build.rs` компилирует `federation.proto` и включает SQL из `migrations/` в бинарник. После изменения этих файлов пересоберите сервер.
:::

### Сборка Linux ARM64 на AMD64

Для сборки Linux ARM64 на AMD64 используйте `docker/arm64.Dockerfile`.

- Компилятор protobuf работает на машине сборки, а компоновщик и библиотеки OpenSSL должны поддерживать целевой `aarch64-unknown-linux-gnu`.
- Итоговый образ содержит `/pepeunit`. Запускайте извлечённый файл в системе с glibc и OpenSSL 3.

## Выпуск по тегу в GitLab

Для каждого проекта создайте тег версии на проверенном коммите, например `1.8.1`. Тег запускает отдельный пайплайн в своём проекте.

| Проект | Подготовка | Последний этап `release` |
| --- | --- | --- |
| Client | На этапе `tag` задания `tag:linux` и `tag:android` загружают архив AMD64 и APK ARM64 в Package Registry. Задание `tag:web` публикует образ в Docker Hub | Проверяет тег и пакеты, публикует или сверяет `SHA256SUMS`, создаёт или обновляет GitLab Release со ссылками на файлы |
| Server | На этапе `build` задание `build:image` собирает образ. На этапе `tag` задания `tag` и `tag:arm64` публикуют образ AMD64 в Docker Hub и бинарник ARM64 в Package Registry | Проверяет наличие бинарника и добавляет ссылку на него в GitLab Release |

Публикация ждёт успешного завершения всех обязательных заданий предыдущих этапов. Если сборка прервалась, повторите упавшее задание на том же коммите. Для другого коммита используйте новый номер версии. Сервер повторно использует опубликованный файл ARM64 по тегу, а клиент хранит пакеты по тегу и SHA коммита.

### Релизный Runner

1. В `Settings → CI/CD → Runners` создайте [проектный Runner](https://docs.gitlab.com/ci/runners/runners_scope/) с тегом `shell-main-pc`. Отключите `Run untagged jobs`, включите `Protected` и защитите теги версий в обоих проектах. Назначьте Runner только доверенным проектам.
2. На машине Linux AMD64 выполните [регистрацию](https://docs.gitlab.com/runner/register/) через `gitlab-runner register`. Укажите URL своего GitLab, токен Runner и исполнитель `shell`. Сборке `build:image` сервера нужен отдельный Runner с тегом `shell-build-runer`.
3. Проверьте от имени пользователя службы доступ к Docker, Git, Bash, curl, jq, flock и sha256sum. Выполните `docker login` для публикации в Docker Hub. Доступ к системному Docker даёт [права уровня root](https://docs.docker.com/engine/install/linux-postinstall/).
4. Проверьте доступность `CI_ACCESS_TOKEN` и ключа подписи Android в защищённых заданиях клиента. Для сервера GitLab выдаёт `CI_JOB_TOKEN` на время задания.

## Документация в клиенте

1. Создайте статьи с одинаковым путём в `docs/ru` и `docs/en`. Начните с одного заголовка первого уровня и сохраните порядок уровней в переводе.
2. Добавьте по одной ссылке без расширения `.md` в `sidebar.json` каждого языка. Новую папку ресурсов зарегистрируйте в `pubspec.yaml`.
3. Проверьте ссылки на разделы в статьях и подсказках. Для действия экрана используйте его идентификатор из `lib/library/screen_tree.dart`. Общие подсказки имеют имена `common.<действие>.md`.
4. Запустите `make test T=test/library_test.dart`. Проверьте поиск по имени параметра и переход по ссылке с возвратом в исходную статью.

## Что запускать перед коммитом

| Репозиторий | Проверки |
| --- | --- |
| Server | `make lint`, `make test-module`, для работы с базами и API [интеграционные тесты и API E2E](/development-pepeunit/tests/integration-test) |
| Client | `flutter analyze` и `flutter test`. Для встроенной документации `flutter test test/library_test.dart` |
| Deploy | `bash make_env.sh` на копии файла примера и `docker compose config --quiet` |

### Локальный запуск сервера

Сервер использует Rust из `rust-toolchain.toml`. Сначала настройте тестовую инфраструктуру и [окружение](/deployment/env-variables/backend).

1. Загрузите зависимости командой `make install`.
2. Выполните `make build` для сборки `bin/pepeunit`.
3. Запустите сервер на порту 5000 командой `make start`.

Чтобы при запуске бинарника выбрать другой порт, используйте `bin/pepeunit serve --port 5291`.

## Что менять вместе с кодом

| Изменение | Сопутствующая правка |
| --- | --- |
| Маршрут или действие клиента | Строка дерева `lib/library/screen_tree.dart` и подсказки в `tooltip/ru` и `tooltip/en` |
| Статья | Одноимённые статьи и строки в `docs/ru/sidebar.json` и `docs/en/sidebar.json` |
| REST или код ошибки | OpenAPI сервера, вызовы и локализованные тексты клиента |
| Поле настроек | [Справочник настроек](/deployment/instance-settings), настройки клиента и соответствующие тесты |
| Миграция баз | `make migration-create NAME=example DB=postgres`. Допустимы `postgres`, `clickhouse`, `both`. SQL-миграции лежат в `migrations/` |

- Для обновления схемы тестовой базы используйте `make migration-upgrade`.
- Клиент этой версии поддерживает серверы 1.6.x, 1.7.x и 1.8.x. Сверяйте окно `backendCompatible` в `lib/api/backend_version.dart` при изменениях REST.

## TBD

Trunk-based development. Работа идёт в основной ветке `master` через короткоживущие ветки и ревью.

Где нужна возможность включать функцию отдельно для инстанса, используются флаги `pu_ff_*` в [настройках](/deployment/instance-settings).

## Соглашение об именовании коммитов

Используйте краткие английские заголовки с типом и областью изменения.

- `fix(firmware): preserve UnitIO IDs`
- `docs(api): describe resource history`
