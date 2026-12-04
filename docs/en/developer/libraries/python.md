# Python

The client requires Python 3.12 or later and uses Paho MQTT and HTTPX. Install the revision that supports the 1.6 protocol from Git.

## Installation

```bash
python -m pip install 'pepeunit-client @ git+https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client.git@661d2e75e1454d6d4c8ac2d4d97debc51a0c4712'
```

The built-in MQTT transport in this revision uses a plain TCP connection. If the broker requires TLS, supply a custom `mqtt_client` configured for TLS.

## Example

Create a Unit with the `set_sampling` input from the [manifest example](/developer/files/struct-unit-yml#minimal-example) or substitute your own input name. Save the firmware archive's `.env` next to the program and run it from that directory. On connect, the library fetches topic addresses and QoS from `io_topics.yml`.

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

To send a value, call `unit.publish_to_topics("temperature", 22.5)` with an output name from the manifest. The repository has a complete example with handlers, [Unit Storage](/developer/state-storage-unit), and encryption. [Python SDK source](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_python_client)
