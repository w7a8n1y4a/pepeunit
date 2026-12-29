# State and logs over MQTT

The `v1` dictionary adds `state` and `log` outputs. Read their addresses and QoS values from [`io_topics.yml`](/developer/files/struct-io-topics-yml). Both messages use JSON.

## state

Publish state after startup and periodically at `PU_STATE_SEND_INTERVAL` from the [environment](/developer/files/struct-env-json).

The required `pu_tag_version` field contains the installed tag name. The server uses it to show the version and confirm installation.

**Minimal report**

`{"pu_tag_version":"v2.0.0"}`

- `v2.0.0` is an example program tag. An empty string is rejected.
- If the instance has selected a newer version while the previous program is running, continue reporting the previous tag.
- Publish again after restarting to confirm [Update](/developer/mqtt/default-mqtt-command#update).

Both outputs default to QoS 0. The next publication can replace a missed report.

Use only dictionary fields in `state`. Declare a separate output in the [manifest](/developer/files/struct-unit-yml) for sensor readings.

### Full report

```json
{
  "pu_tag_version": "v2.0.0",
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

Numeric values are integers. The dictionary uses UCUM unit codes `ms`, `By`, and `Hz`.

The client uses the reported memory totals and available bytes to calculate usage and shows the latest data in [`Unit status`](/user/unit/manage#unit-status) on the overview.

### Field constraints

- Send nonnegative numbers, with at least 1 for `cpu.cores`.
- Each network field allows up to 45 bytes.
- If the clock is unsynchronized, send only `time.uptime` in the time block.
- The `PU_STATE_SEND_INTERVAL` interval uses seconds. Both `time` fields use milliseconds.

## log

Send a nonempty array of entries.

| Field | Requirement |
| --- | --- |
| `level` | Required. Case-sensitive level — `Debug`, `Info`, `Warning`, `Error` or `Critical` |
| `text` | Required. Up to 4096 bytes per entry |
| `create_datetime` | Optional. Event time in ISO 8601 |

```json
[{"level":"Info","text":"Sampling started","create_datetime":"2026-01-15T12:00:00Z"}]
```

### Preparing batches

1. Filter entries by `PU_MIN_LOG_LEVEL` and bound local history with `PU_MAX_LOG_LENGTH`.
2. Split large logs into batches based on the total encoded JSON size. Truncate text at a UTF-8 character boundary.
3. Input names and packet sizes suffice for diagnostics. Keep tokens, passwords and `.env` contents out of logs.

The local logger can send new entries as it runs and publish buffered entries after [`LogSync`](/developer/mqtt/default-mqtt-command#logsync). Each MQTT message is a batch, including when it contains a single entry.

### Storage and event times

DataPipe stores the whole JSON array as one text sample. The default `TimeWindow` keeps every accepted batch for 86,400 seconds from receipt.

- DataPipe stores each log entry's valid device time in UTC.
- For a missing, invalid or pre-2020 date, it uses the MQTT batch's receipt time plus the entry's zero-based position in seconds.
- The journal orders entries by this event time.
- The batch's receipt time remains the basis for its retention and the dashboard's time range.

The creator reads individual entries in `Logs` on the Unit card. The creator can change collection and retention in the [DataPipe settings for the `log` output](/user/datapipe/datapipe#unit-logs).
