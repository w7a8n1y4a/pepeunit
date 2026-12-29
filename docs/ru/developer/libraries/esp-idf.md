# ESP-IDF

[Компонент Pepeunit](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client) рассчитан на семейство ESP32 с современным ESP-IDF.

Для ESP8266 нужен клиент под отдельный SDK. [Руководство по сборке](https://git.pepemoss.com/pepe/pepeunit/env/esp_idf_builder/-/blob/master/AGENTS.md).

## Пример на ESP32-C6

1. Создайте [тестовый аппарат](/developer/libraries/framework), укажите `PUC_WIFI_SSID` и `PUC_WIFI_PASS`, сохраните настройки. Скачайте полный `.env` в `examples/basic/.env` репозитория компонента.
2. Проверьте модель платы, последовательный порт и разметку. [Пример](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_esp_idf_client/-/tree/master/examples/basic) рассчитан на флеш-память 4 МиБ.
3. Подключите тестовую плату. Makefile запускает инструменты ESP-IDF в Docker. Подставьте свой порт и чип.

:::warning Перед прошивкой
`make install` записывает прошивку и стирает область для загрузки окружения. Сохраните нужные данные до прошивки.
:::

```bash
cd examples/basic
make build CHIP=esp32c6
make install CHIP=esp32c6 PORT=/dev/ttyACM0
make monitor PORT=/dev/ttyACM0
```

### Проверка на плате

1. После получения адреса и подтверждения подписок проверьте `output_counter`.
2. Измените `DELAY_PUB_MSG` и отправьте `EnvUpdate`.
3. Убедитесь, что настройка сохраняется после отключения питания.

## Своя прошивка

1. Поместите SDK в `components/pepeunit_esp_idf_client`.
2. Добавьте `REQUIRES pepeunit_esp_idf_client` в компонент приложения и подключите `pu_client.h`.
3. Начните с `PU_CLIENT_CONFIG_DEFAULT()`, затем вызовите `pu_client_create` и `pu_client_start`.

### Сеть и настройки

- При собственном управлении сетью задайте `manage_wifi = false` и запускайте клиент после подключения.
- Включите набор сертификатов ESP для HTTPS. Параметр `mqtt_tls` задаёт TLS брокера отдельно.
- Первичное окружение запишите через `pu_storage_nvs_provision_env`.
- Проверьте размер в байтах. Стандартные пределы SDK составляют 16 КиБ для `.env` и 32 КиБ для карты.

**Обмен данными**

- Обрабатывайте входы в `callbacks.on_input`, настройки в `callbacks.on_config_reloaded`.
- Публикуйте по имени через `pu_client_publish_to_topics` или `pu_client_publish_to_topics_bin`.

### Обновление по OTA

- Для штатного OTA подготовьте два раздела приложения и публикуйте образ приложения.
- Новая версия должна подтвердить успешный запуск. В примере это происходит после подключения к MQTT.

Если используете готовую прошивку, следуйте её инструкции и разметке, например [wifi_relay](https://git.pepemoss.com/pepe/pepeunit/units/esp_idf/wifi_relay/-/blob/master/unit.yml).
