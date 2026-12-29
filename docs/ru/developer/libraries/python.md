# Python

Для [Python SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client/-/blob/master/README.md) нужен Python 3.12 или новее.

## Запуск примера

1. Возьмите исходники SDK и подготовьте [тестовый аппарат](/developer/libraries/framework).
2. Сохраните его окружение как `example/.env`.
3. В Linux или macOS выполните команды из корня библиотеки.

```bash
python -m venv .venv
.venv/bin/python -m pip install .
.venv/bin/python example/basic.py
```

[Пример basic.py](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client/-/blob/master/example/basic.py) публикует счётчик по таймеру и записывает `example/log.ndjson`.

На Windows используйте `.venv\Scripts\python.exe`.

## Обработка входа

В собственной программе можно отправлять полученное число на выход. Сохраните `.env` в рабочей папке программы.

:::warning Зацикливание сообщений
Не создавайте обратную связь с тем же входом, иначе сообщения будут ходить по кругу.
:::

```python
from pepeunit_client import PepeunitClient

unit = PepeunitClient(
    env_file_path=".env",
    log_file_path="log.ndjson",
    enable_mqtt=True,
)

def handle_input(client, message):
    if client.io_topics.input_name(message.topic) == "input_counter":
        try:
            value = int(message.payload)
        except ValueError:
            client.logger.warning("Invalid counter")
            return
        client.publish_to_topics("output_counter", value, codec="json")

unit.set_mqtt_input_handler(handle_input)
unit.connect()
try:
    unit.run_main_cycle()
finally:
    unit.disconnect()
```

### Основной цикл и публикация

- `run_main_cycle()` блокирует поток.
- Для периодической работы зарегистрируйте `set_output_handler` до запуска.
- Для остановки вызовите `stop_main_cycle()`.

| Что передаёте | Параметр |
| --- | --- |
| Значение Python | `codec="json"` |
| Текст | `codec="utf8"` |
| Байты | `codec="raw"` |
| Готовое сообщение | Опустите `codec` |

### Изменения во время работы

- После `EnvUpdate` читайте актуальные значения из `client.settings`. Через `set_env_update_handler` можно перенастроить прикладной таймер.
- Для MQTT с TLS передайте в `mqtt_tls` настроенный `ssl.SSLContext`.
- Штатный обработчик `Update` устанавливает ZIP, TAR, TGZ и TAR.GZ.
- Для другой схемы установки задайте `set_custom_update_handler`. Сверяйте версию после перезапуска.

[AGENTS.md для Unit](/developer/unit/AGENTS) · [Файлы релиза](/developer/release-assets).
