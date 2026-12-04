# Frontend

## Frontend в широком смысле

Клиент Pepeunit использует REST API [Backend](/deployment/dependencies/backend). [Grafana](/deployment/dependencies/grafana) показывает панели и графики IO по отдельному адресу `/grafana/`.

## Frontend-сервис

Контейнер `frontend` отдаёт веб-сборку Flutter на порту 80 внутри Docker. [Инструкция для 1.6](/deployment/docker/deploy) собирает её из исходников и публикует через общий Nginx. Клиент совместим с сервером 1.6.x. Нативные сборки для Linux, macOS, Windows, Android и iOS используют те же экраны. Ссылки на приложения находятся в `Библиотека` → `О приложении`.

### Как клиент узнаёт свой инстанс

На вебе контейнер создаёт `instance-config.json` из [`INSTANCE_URL`](/deployment/env-variables/frontend). Адрес можно изменить через `Сеть`. Для нативных сборок `INSTANCE_URL` задаётся при сборке.
