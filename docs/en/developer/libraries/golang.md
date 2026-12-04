# Go

The checked Go SDK uses Paho MQTT and reads `env.json` and `schema.json`. To connect to 1.6, update configuration loading, subscriptions, and system message handlers. [SDK repository](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client)

## The 1.6 contract

1. Read [`.env`](/developer/files/struct-env-json) from the new Unit's archive.
2. Fetch [`io_topics.yml`](/developer/files/struct-io-topics-yml) and apply its topic addresses and QoS.
3. Handle [system JSON commands](/developer/mqtt/default-mqtt-command) and use the manifest's [message formats](/developer/mqtt/struct-topic-messages).

See the [migration guide](/developer/migration-1-6) for the full sequence.
