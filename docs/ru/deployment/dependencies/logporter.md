# Logporter

Контейнер `logporter` собирает метрики контейнеров через Docker API. Эндпоинт `http://logporter:9333/metrics` используется двумя потребителями. Prometheus собирает метрики для графиков Docker в Dashboard инстанса, а сервер 1.6 читает CPU, RAM и сетевые счётчики для [истории ресурсов инстанса](/deployment/instance-settings#ресурсы). Адрес сервера задаётся через `PU_LOGPORTER_URL`.
