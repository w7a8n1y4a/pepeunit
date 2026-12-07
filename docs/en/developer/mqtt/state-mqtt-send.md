# State and logs over MQTT

The `v1` dictionary adds `state` and `log` outputs. Read their addresses and QoS values from [`io_topics.yml`](/developer/files/struct-io-topics-yml). Both messages use JSON.

## state

Publish state after startup and periodically at `PU_STATE_SEND_INTERVAL` from the [environment](/developer/files/struct-env-json). The required `pu_tag_version` field contains the installed tag name. The server uses it to show the version and confirm installation.

```json
{
  "pu_tag_version": "v1.6.1",
  "millis": 15000,
  "mem_free": 24576,
  "mem_alloc": 16384,
  "freq": 80000000,
  "ifconfig": ["192.0.2.10", "255.255.255.0", "192.0.2.1", "192.0.2.1"]
}
```

The optional fields describe milliseconds, memory, frequency in hertz, and the network. `ifconfig` contains four strings for the IP, netmask, gateway, and DNS. `statvfs` contains ten nonnegative integers from the corresponding call. Send the measurements your device can provide. The client shows them in [`Information`](/user/unit/manage#information).

## log

Send a nonempty array of entries. Each entry has `level` and `text` and may include `create_datetime` in ISO 8601. Levels are case-sensitive and use `Debug`, `Info`, `Warning`, `Error`, and `Critical`. The dictionary limits each entry's text to 4096 bytes.

```json
[{"level":"Info","text":"Sampling started","create_datetime":"2026-01-15T12:00:00Z"}]
```

The local logger can send new entries as it runs and publish buffered entries after [`LogSync`](/developer/mqtt/default-mqtt-command#logsync). Each MQTT message is a batch, including when it contains a single entry. DataPipe stores the whole JSON array as one text sample. The default `TimeWindow` keeps every accepted batch for 86,400 seconds from receipt.

The creator reads individual entries in `Control unit` → `Logs`. An entry with no timestamp uses the batch receipt time. The creator can change collection and retention in the [DataPipe settings for the `log` output](/user/datapipe/datapipe#unit-logs).
