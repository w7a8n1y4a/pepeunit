# Grafana

Сервис `grafana` обслуживает `/grafana/` и хранит настройки в томе `grafana_data`. Он рисует [пользовательские панели](/user/dashboards) по данным REST API 1.6 и показывает [мониторинг](/deployment/monitoring) на источниках Prometheus и Loki. Для интеграции включите `pu_ff_grafana_integration_enable` и задайте [реквизиты администратора](/deployment/env-variables/grafana).

## Вход в Grafana

Пользователь открывает панель из клиента. Pepeunit создаёт отдельную организацию с ролью `Editor` и выполняет вход через [одноразовый билет](/development-pepeunit/mechanics/authentication#вход-в-grafana). Администратор Grafana входит по реквизитам контейнера и управляет панелями мониторинга в `Main Org`.

Сервер использует публичный адрес из `PU_DOMAIN` для запросов к Grafana. Этот адрес и OAuth-адреса API должны открываться из контейнеров. Provisioning для мониторинга хранится в `data/grafana/provisioning`.
