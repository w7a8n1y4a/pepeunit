# Установка Docker и Compose

## Что нужно на сервере

Для [развёртывания Pepeunit](/deployment/docker/deploy) нужны Docker Engine, плагин Docker Compose с поддержкой `!override` и `!reset`, Python 3 и Git. Docker должен запускать образы для архитектуры сервера, в том числе [ClickHouse](/deployment/dependencies/clickhouse).

## Установка Docker

На Linux установите Docker Engine по инструкции для своего дистрибутива и запустите службу Docker. На macOS и Windows для локальной разработки можно использовать Docker Desktop. [Документация Docker Engine](https://docs.docker.com/engine/install/)

## Установка Docker Compose

В Linux используйте плагин Compose. Docker Desktop включает его. Проверьте версии движка и плагина.

```bash
docker version
docker compose version
```

[Установка Compose](https://docs.docker.com/compose/install/)

## Установка Python и Git

Установите пакеты `python3` и `git` из репозитория дистрибутива. Python нужен для `make_env.py` из репозитория развёртывания.

```bash
python3 --version
git --version
```
