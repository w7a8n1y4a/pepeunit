# MicroPython

The checked microcontroller SDK uses `env.json` and `schema.json`. When porting, download and parse the current formats within the device's memory budget, then restore subscriptions when it reconnects to the broker. [SDK repository](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_micropython_client)

## The 1.6 contract

1. Read [`.env`](/developer/files/struct-env-json) from the new Unit's archive.
2. Fetch [`io_topics.yml`](/developer/files/struct-io-topics-yml) and apply its topic addresses and QoS.
3. Handle [system JSON commands](/developer/mqtt/default-mqtt-command) and use the manifest's [message formats](/developer/mqtt/struct-topic-messages).

See the [migration guide](/developer/migration-1-6) for the full sequence.
