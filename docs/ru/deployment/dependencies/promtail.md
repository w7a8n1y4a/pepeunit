# Promtail

В проверенном Compose-файле `pepeunit_deploy` сервис `promtail` отправляет контейнерные логи в [Loki](/deployment/dependencies/loki) по конфигурации `data/promtail/config.yml`. Метка `app="backend"` используется в ежедневной сводке ошибок и на панели Backend.

Поддержка Promtail завершилась 2 марта 2026 года. При переходе на Grafana Alloy или другой поддерживаемый сборщик сохраните метку `app="backend"` для серверных логов. [Руководство Grafana по миграции](https://grafana.com/docs/grafana-cloud/send-data/alloy/set-up/migrate/from-promtail/)
