# Переменные Frontend

`INSTANCE_URL` — полный URL портрета инстанса, например `https://unit.example.com/pepeunit/api/v1/instances/current`. `make_env.py` собирает его из [файла настроек](/deployment/docker/deploy#файл-настроек).

В веб-сборке контейнер записывает значение в `instance-config.json` при старте. От этого же адреса берётся домен превью Open Graph. Для нативного приложения можно передать `--dart-define=INSTANCE_URL=...` при сборке. Значение, заданное при сборке, имеет приоритет. Если адрес не задан, выберите [избранный инстанс](/user/network#избранный-инстанс) в приложении.

`CLIENT_VERSION` задаёт версию сборки, которая показывается в `О приложении`. При сборке Flutter передайте её через `--dart-define=CLIENT_VERSION=...`.
