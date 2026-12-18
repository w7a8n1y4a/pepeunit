# State and logs over MQTT

The `v1` dictionary adds `state` and `log` outputs. Read their addresses and QoS values from [`io_topics.yml`](/developer/files/struct-io-topics-yml). Both messages use JSON.

## state

Publish state after startup and periodically at `PU_STATE_SEND_INTERVAL` from the [environment](/developer/files/struct-env-json). The required `pu_tag_version` field contains the installed tag name. The server uses it to show the version and confirm installation.

```json
{
  "pu_tag_version": "v1.6.1",
  "time": {
    "uptime": 15000,
    "current_datetime": 1768478400000
  },
  "memory": {
    "ram_free": 24576,
    "ram_size": 40960,
    "flash_free": 1048576,
    "flash_size": 4194304
  },
  "network": {
    "ip": "192.0.2.10",
    "netmask": "255.255.255.0",
    "gateway": "192.0.2.1"
  },
  "cpu": {
    "frequency": 80000000,
    "cores": 2
  }
}
```

Each block and each field inside it is optional. Send the measurements the device can provide and omit unavailable fields.

| Field | Value |
| -- | -- |
| `time.uptime` | Milliseconds since the Unit client initialized. Firmware that starts at boot can report milliseconds since device startup. |
| `time.current_datetime` | Device clock as a Unix timestamp in milliseconds since 1970-01-01 00:00:00 UTC. |
| `memory.ram_free`, `memory.ram_size` | Available and total RAM in bytes. |
| `memory.flash_free`, `memory.flash_size` | Available and total persistent storage in bytes, measured on the filesystem or partition used by the Unit. |
| `network.ip`, `network.netmask`, `network.gateway` | Device IP address, subnet mask, and default gateway on the same interface. |
| `cpu.frequency` | CPU frequency in hertz. |
| `cpu.cores` | Number of logical CPU cores. |

Numeric values are integers. The dictionary uses UCUM unit codes `ms`, `By`, and `Hz`. The client uses the reported memory totals and available bytes to calculate usage and shows the latest data in [`Unit status`](/user/unit/manage#unit-status) on the overview.

## log

Send a nonempty array of entries. Each entry has `level` and `text` and may include `create_datetime` in ISO 8601. Levels are case-sensitive and use `Debug`, `Info`, `Warning`, `Error`, and `Critical`. The dictionary limits each entry's text to 4096 bytes.

```json
[{"level":"Info","text":"Sampling started","create_datetime":"2026-01-15T12:00:00Z"}]
```

The local logger can send new entries as it runs and publish buffered entries after [`LogSync`](/developer/mqtt/default-mqtt-command#logsync). Each MQTT message is a batch, including when it contains a single entry. DataPipe stores the whole JSON array as one text sample. The default `TimeWindow` keeps every accepted batch for 86,400 seconds from receipt.

DataPipe stores each log entry's valid device time in UTC. For a missing, invalid or pre-2020 date, it uses the MQTT batch's receipt time plus the entry's zero-based position in seconds. The journal orders entries by this event time. The batch's receipt time remains the basis for its retention and the dashboard's time range.

The creator reads individual entries in `Control unit` → `Logs`. An entry with no timestamp uses the batch receipt time. The creator can change collection and retention in the [DataPipe settings for the `log` output](/user/datapipe/datapipe#unit-logs).
