# Установка Docker и Compose

## Что нужно на сервере

Для [развёртывания Pepeunit](/deployment/docker/deploy) нужны Docker Engine, плагин Docker Compose с поддержкой `!override` и `!reset`, Git, Bash 4.3 или новее и стандартные утилиты Linux. Docker должен запускать образы для архитектуры сервера, в том числе [ClickHouse](/deployment/dependencies/clickhouse).

## Установка Docker

На Linux установите Docker Engine по инструкции для своего дистрибутива и запустите службу Docker. На macOS и Windows для локальной разработки можно использовать Docker Desktop. [Документация Docker Engine](https://docs.docker.com/engine/install/)

## Установка Docker Compose

В Linux используйте плагин Compose. Docker Desktop включает его. Проверьте версии движка и плагина.

```bash
docker version
docker compose version
```

[Установка Compose](https://docs.docker.com/compose/install/)

## Оболочка и Git

Для запуска `make_env.sh` нужны Bash 4.3 или новее и стандартные утилиты Linux, в том числе `sha256sum` из coreutils и `flock` из util-linux. Установите Git, чтобы клонировать и обновлять репозиторий развёртывания. Установите на хосте пакет `acl`. Скрипт использует `setfacl`, чтобы разрешить Backend (UID `10001`) читать `identity.pem`.

```bash
bash --version
git --version
setfacl --version
```
