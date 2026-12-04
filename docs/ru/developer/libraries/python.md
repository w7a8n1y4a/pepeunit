# Python

Клиент для Python 3.12 и новее использует Paho MQTT и HTTPX. Установите ревизию с поддержкой протокола 1.6 из Git.

## Установка

```bash
python -m pip install 'pepeunit-client @ git+https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client.git@661d2e75e1454d6d4c8ac2d4d97debc51a0c4712'
```

Встроенный MQTT-транспорт этой ревизии использует обычное TCP-подключение. Если брокер требует TLS, передайте свой `mqtt_client` с настроенным TLS.

## Пример

Создайте Unit с входом `set_sampling` из [примера манифеста](/developer/files/struct-unit-yml#минимальный-пример) или подставьте имя своего входа. Сохраните `.env` из архива рядом с программой и запустите её из этой папки. При подключении библиотека получит адреса и QoS из `io_topics.yml`.

```python
from paho.mqtt.client import MQTTMessage
from pepeunit_client import PepeunitClient


def receive(unit: PepeunitClient, message: MQTTMessage) -> None:
    name = unit.io_topics.input_name(message.topic)
    if name == "set_sampling":
        unit.logger.info(f"{name}: {message.payload!r}")


unit = PepeunitClient(
    env_file_path=".env",
    log_file_path="log.ndjson",
    enable_mqtt=True,
)
unit.set_mqtt_input_handler(receive)
unit.connect()
try:
    unit.run_main_cycle()
finally:
    if unit.mqtt_client is not None:
        unit.mqtt_client.disconnect()
```

Чтобы отправить значение, вызовите `unit.publish_to_topics("temperature", 22.5)`, указав имя выхода из манифеста. В репозитории есть полный пример с обработчиками, [хранилищем Unit](/developer/state-storage-unit) и шифрованием. [Исходники Python SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client)
