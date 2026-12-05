# Мониторинг инстанса

## Сервисы

[Prometheus](/deployment/dependencies/prometheus) собирает метрики REST, брокера и Docker. [Logporter](/deployment/dependencies/logporter) отдаёт метрики контейнеров. [Loki](/deployment/dependencies/loki) хранит журналы от [сборщика](/deployment/dependencies/promtail).

Сервер раз в минуту читает метрики Logporter и замеряет размеры PostgreSQL и ClickHouse. [История ресурсов](/deployment/instance-settings#ресурсы) доступна владельцу в Pepeunit. Ежедневная сводка об ошибках получает журналы Backend из Loki.

## Grafana Dashboards

Штатные панели мониторинга подключаются из `data/grafana/provisioning/dashboards` в `Main Org` Grafana. Они доступны администратору Grafana. [Панели пользователей](/user/dashboards) создаются в организациях пользователей.

| Панель | Что показывает |
| --- | --- |
| Docker Logs | Логи контейнеров |
| Backend Aggregated Logs | Сгруппированные события Backend с выбором уровня |
| Backend Load Metrics | Запросы к серверу и их длительность |
| EMQX Load Metrics | Нагрузка MQTT |
| Docker Resource Metrics | CPU, память, диск и сеть контейнеров |

## Выключение мониторинга

Отдельно управляются сбор метрик Prometheus, данные Loki и история ресурсов. Чтобы выключить публикацию метрик сервера, измените `pu_ff_prometheus_enable`. Если убираете Prometheus или Loki из своего Compose, обновите зависимости сервисов и provisioning Grafana. При отключении Logporter сервер теряет источник замеров CPU, RAM и сети. Grafana может продолжать обслуживать пользовательские панели через REST.
