# Установка Docker и Compose

## Что нужно на сервере

Для [развёртывания Pepeunit](/deployment/docker/deploy) подготовьте Linux-хост с доступом к Docker и реестру образов.

- Проверьте архитектуру хоста. Все образы, включая [ClickHouse](/deployment/dependencies/clickhouse), должны её поддерживать.
- Выберите диск с поддержкой ACL. Оставьте место под базы, резервные копии и временные файлы.
- Для второй установки или проверки восстановления используйте другой Docker-хост. У стека фиксированные имена контейнеров.

## Установка Docker

На Linux установите Docker Engine по инструкции для своего дистрибутива и запустите службу Docker. На macOS и Windows для локальной разработки можно использовать Docker Desktop. [Документация Docker Engine](https://docs.docker.com/engine/install/)

## Установка Docker Compose

В Linux установите плагин Compose с поддержкой `!override` и `!reset`. В Docker Desktop он уже есть. Проверьте версии движка и плагина.

```bash
docker version
docker compose version
```

[Установка Compose](https://docs.docker.com/compose/install/)

- В `docker version` должны быть `Client` и `Server`. Если доступен только клиент, проверьте службу Docker и права на сокет.
- Если Compose не распознаёт `!override`, обновите плагин до настройки [обратного прокси](/deployment/nginx#nginx-reverse-proxy).

## Оболочка и Git

| Утилита | Назначение |
| --- | --- |
| Git | Клонирование и обновление репозитория развёртывания |
| Bash 4.3+ | Запуск `make_env.sh` |
| `sha256sum`, `flock` | Стандартные утилиты из `coreutils` и `util-linux` для генератора |
| `setfacl` из `acl` | Доступ на чтение `identity.pem` для Backend с UID `10001` |

```bash
bash --version
git --version
setfacl --version
```

### Проверка хоста

Выполните на хосте Docker.

```bash
command -v sha256sum flock tar awk curl
docker info --format '{{.OSType}}/{{.Architecture}}'
ls -l /proc/stat /proc/meminfo /proc/1/net/{dev,route,ipv6_route}
```

- **Метрики.** Для [мониторинга](/deployment/monitoring) нужны счётчики `/proc`. Если `ipv6_route` отсутствует, исключите из Compose только это монтирование.
- **Ключ.** Для генерации и проверки нужен OpenSSL с ML-DSA-87 либо доступ к образу Backend.
- **Права.** Если `setfacl` сообщает `Operation not supported`, перенесите файлы на диск с ACL. Не открывайте приватный ключ на чтение всем пользователям.
