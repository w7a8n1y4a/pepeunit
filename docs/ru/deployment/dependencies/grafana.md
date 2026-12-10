# Grafana

Сервис `grafana` показывает [мониторинг инстанса](/deployment/monitoring) на источниках Prometheus и Loki по адресу `/grafana/`. Его настройки хранятся в томе `grafana_data`. [Пользовательские панели DataPipe](/user/dashboards) открываются в Pepeunit.

## Вход в Grafana

Администратор входит с [реквизитами контейнера](/deployment/env-variables/grafana) и управляет панелями мониторинга в `Main Org`. Флаг `pu_ff_grafana_integration_enable` включает настройку прав на служебные панели при запуске сервера. Backend обращается к Grafana по публичному адресу из `PU_DOMAIN`. Provisioning мониторинга хранится в `data/grafana/provisioning`.
