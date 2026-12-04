# Message processing in 1.6

In 1.6, the MQTT processor runs in the Rust Backend process. It receives messages from EMQX on `PU_DOMAIN/+`, matches the topic UUID to its [`unit.yml`](/developer/files/struct-unit-yml) declaration, and applies the [contract](/developer/mqtt/struct-topic-messages).

## Processing stages

1. Count the request and its bytes on the known IO, then decode and validate the message.
2. Process the standard `state` and `log` outputs using the [dictionary](/developer/mqtt/state-mqtt-send). Resolve linked routes for custom outputs.
3. For `broadcast`, check all linked inputs. For `selected-link`, resolve the selected input and `data`. Convert types and units, validate against the destination contract, and publish at its QoS.
4. For active [DataPipe](/user/datapipe/datapipe) pipelines, apply the pipeline filters, store the result, and create alerts when conditions match.

The IO card shows its latest processing error. [Inputs and outputs](/user/unit/io).

## UnitIO resource history

`GET /pepeunit/api/v1/unit_ios/{uuid}/resources` returns hourly ClickHouse windows for up to 90 days. The API calculates average requests and bytes per second and reports the DataPipe storage increment. For the current window, the rate uses the elapsed part of the hour. The client shows this on the IO's `Resources` cell.

## Instance resource history

Once a minute, the server reads CPU, RAM, and network metrics from Logporter and the sizes of PostgreSQL and ClickHouse. History is available to the owner in [instance resources](/deployment/instance-settings#resources). Monthly consumption is estimated from available samples.

## Manifest synchronization

The server reads version settings, IO records, and links from PostgreSQL. It loads definitions from the Git cache for selected commits and reuses them when the revision stays the same. A change to a Unit, link, or pipeline signals a configuration reload. The periodic refresh uses `pu_datapipe_config_sync_interval`.

After a refresh, the processor uses the new types and routes. When changing a schema, check the current subscriptions and payload types after installing firmware. Link changes update forwarding on the server. [Manage links](/user/unit/io#links).
