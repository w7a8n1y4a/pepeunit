# Logporter

Контейнер `logporter` собирает метрики контейнеров через Docker API. Prometheus опрашивает `http://logporter:9333/metrics` для графиков Docker в Dashboard инстанса.
