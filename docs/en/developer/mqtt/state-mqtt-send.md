# State and logs over MQTT

The `v1` dictionary adds `state` and `log` outputs. Read their addresses and QoS values from [`io_topics.yml`](/developer/files/struct-io-topics-yml). Both messages use JSON.

## state

Publish state after startup and periodically at `PU_STATE_SEND_INTERVAL` from the [environment](/developer/files/struct-env-json). The required `pu_commit_version` field contains the commit actually installed. The server uses it to show the version and confirm installation.

```json
{
  "pu_commit_version": "0123456789abcdef0123456789abcdef01234567",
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

The local logger can send new entries as it runs and publish buffered ones after [`LogSync`](/developer/mqtt/default-mqtt-command#logsync). The server applies the configured retention time. The creator reads the log in `Control unit` → `Logs`.
