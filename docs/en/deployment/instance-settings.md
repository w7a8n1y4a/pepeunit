# Instance settings

## Instance parameters

- [Environment variables](/deployment/env-variables/backend) set addresses, keys, and connections at startup.
- Flags, limits, retention periods, and Telegram settings are stored in PostgreSQL and included in [backups](/deployment/docker/backup-update).

## Who changes them and how

### In the app

The `Owner` opens `Federation` → the favorite instance → `Settings`. The form shows allowed ranges.

A fresh installation uses the defaults from the SQL migrations listed below.

### Through REST

REST provides `GET` and `PATCH /api/v1/instance/settings`.

1. For REST, send the owner JWT in `x-auth-token`.
2. Read the current values first, then `PATCH` only changed fields with `Content-Type: application/json`.

For example, on a public instance the request below sets a 15-second gRPC timeout and a six-hour publication interval.

```json
{
  "pu_instance_grpc_timeout": 15,
  "pu_instance_federation_publication_interval": 21600
}
```

Confirm the result with another `GET`. Keep the settings response private.

- For `422` check value types, units and allowed ranges.
- For `403` confirm the session belongs to this instance’s owner.

## Applying changes

The server saves edits to PostgreSQL.

- Background tasks reread logging and pipeline settings. DataPipe restarts its processor when its runtime settings change.
- EMQX configuration and integrations started at launch are applied when the server instance restarts.

To restart the server, open `Federation` → the favorite instance → `Commands` → `Reboot`. After startup, the `Owner` receives the result in [notifications](/development-pepeunit/mechanics/operations).

The app command restarts the server tasks in the current process.

:::tip
To apply new owner file values, run `bash make_env.sh` and `docker compose up -d` on the host. For template changes follow the [update steps](/deployment/docker/backup-update#update).
:::

## Flags

Setting | Default | What it enables
-- | -- | --
pu_ff_federation_enable | True | Exchange between instances, including delivery over external links
pu_ff_datapipe_enable | True | [DataPipe](/deployment/dependencies/datapipe) and its settings in the client
pu_ff_telegram_bot_enable | False | Telegram Bot. The bot cannot be enabled until the [connection fields](#telegram-bot) are filled in

### Federation

These parameters appear next to the federation flag. Communication requires an [instance key and startup mode](/deployment/env-variables/backend#federation). On a publicly accessible instance, check [gRPC forwarding](/deployment/nginx#checking-routes).

| Setting | Default | Range, s | Purpose |
| --- | --- | --- | --- |
| `pu_instance_grpc_timeout` | 10 | 1..120 | How long to wait for a gRPC response |
| `pu_instance_unit_io_ttl` | 20 | 1..20 | Lifetime of a UnitIO message during delivery between instances |
| `pu_instance_ntp_tolerance` | 1 | 0.001..5 | Time validation tolerance. Also caps half the NTP round-trip time for an accepted sample |
| `pu_instance_federation_publication_interval` | 28800 | 10800..57600 | Scheduled publication interval of a public instance. Defaults to 8 hours, adjustable from 3 to 16 hours |

Disabling federation closes active peer connections.

Before increasing timeouts, check clocks, NTP access and peer status. The gRPC timeout and message lifetime are independent.

#### Peer cleanup

- Automatic cleanup removes `Trust` entries 72 hours after the last successful exchange or after creation if no exchange succeeded.
- The timer for `New` and `Pending` starts at creation.
- `Blocked` entries are retained.

## Instance

### Basic

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_instance_cipher_max_length | 1000000 | 100000..5000000 | Maximum length of the environment and Unit Storage contents, in characters
pu_instance_http_connect_timeout | 15.0 | 1..60 | Connection timeout for outgoing `HTTP` requests, in seconds
pu_instance_http_timeout | 30.0 | 1..120 | Overall timeout for outgoing `HTTP` requests, in seconds
pu_instance_max_pagination_size | 100 | 1..500 | Maximum number of records on a list page
pu_instance_max_state_size | 4096 | 4096..65536 | Maximum size in bytes of a stored Unit state during account import
pu_instance_retention_days | 60 | 1..120 | Legacy parameter. In 1.7 the client hides this setting. See [Federation](#federation) for cleanup rules

### Users

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_instance_user_max_count | 1024 | 1..1000000 | How many Users the instance can have
pu_instance_user_auth_token_expiration | 604800 | 600..604800 | User JWT lifetime in seconds, from 10 minutes to 7 days

### Repositories

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_instance_repo_min_interval_sync | 10 | 1..1800 | Minimum interval between Repo syncs, in seconds

### Unit

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_instance_unit_state_send_interval | 60 | 1..600 | How often a Unit sends its state, in seconds. Goes into `PU_STATE_SEND_INTERVAL` of the [`.env`](/developer/files/struct-env-json) file

### Contacts

Setting | Default | Purpose
-- | -- | --
pu_instance_owner_email | empty | The owner's email, visible to other instances
pu_instance_owner_tg | empty | Telegram contact, for example `@username`
pu_instance_lat | empty | Instance latitude from -90 to 90
pu_instance_lon | empty | Instance longitude from -180 to 180

### GitHub

Setting | Default | Purpose
-- | -- | --
pu_instance_github_token_name | empty | Account name of the `GitHub` token
pu_instance_github_token_pat | empty | GitHub token for reading public repositories. GitHub applies the authenticated account’s quota to requests made with this token

Fill in both fields or leave both empty. Use the eye icon to show or hide the token.

Check token sends the current PAT directly to GitHub. On success, the client shows the account login and the remaining request quota when GitHub provides it. Checking the token does not save changes. Choose Save to apply the new PAT to the instance.

## Resources

The resource history shows CPU and memory usage for the whole Linux VM or machine.

- Memory usage is `MemTotal - MemAvailable`, which treats reclaimable cache as available memory.
- Network usage combines the incoming and outgoing bytes on the selected external interfaces.
- The history also includes database sizes relative to their limits.

The Owner's **Dashboard → Limits** tab shows monthly traffic and current PostgreSQL and ClickHouse usage against the configured limits.

- `GET /api/v1/instance/resources` takes `start_datetime` and `end_datetime` and returns requested samples from the last 90 days.
- Monthly traffic has a separate `GET /api/v1/instance/traffic` endpoint.
- `GET /api/v1/instance/storage` reads the current database sizes and limits in bytes.

| Setting | Default | Purpose |
| --- | --- | --- |
| `pu_instance_pg_size_limit` | `1073741824` | PostgreSQL database size in bytes |
| `pu_instance_cc_size_limit` | `1073741824` | ClickHouse database size in bytes |
| `pu_instance_network_speed_limit` | `16777216` | Combined ingress and egress in bytes per second |
| `pu_instance_network_monthly_traffic_limit` | `3298534883328` | Monthly traffic volume in bytes |
| `pu_instance_network_traffic_reset_day` | `1` | First day of the monthly traffic period, from 1 to 31 |
| `pu_instance_network_interfaces` | Empty | Comma-separated host interface names, for example `eth0,eth1`. Up to 512 characters |

The first four values are positive integers up to `9223372036854775807`. The server uses them to calculate usage and generate [notifications](/user/alerts).

The monthly period starts at midnight UTC on the selected day or on the last day of a shorter month. The monthly volume is estimated from sampled minutes. See [monitoring](/deployment/monitoring) for metric sources.

### Network interfaces

The `Owner` can change **Network interfaces** under **Limits and billing → Instance resources** or via **Dashboard → Limits → Edit limits**. The server reads the setting from PostgreSQL on each sample. When the selected interfaces change, the first reading establishes the new baseline and the following reading provides the next traffic sample.

- An empty setting enables automatic selection from the lowest-metric usable default routes for IPv4 and IPv6. Each interface is counted once.
- Set the list explicitly if a VPN, multiple uplinks, or bridges change where external traffic passes.
- Select interfaces at a single network layer to avoid counting the same traffic twice. The counters include all traffic on the selected interfaces, including LAN traffic.

## REST

The instance Owner edits these settings under **Instance → REST limits**. The server applies them on restart.

- In `observe` mode, requests beyond the HTTP rate and concurrency limits proceed.
- In `enforce` mode, exceeding the request rate returns `429` with `Retry-After`, and running out of slots returns `503`.

Body, download, history, background operation, and outbound request limits apply in both modes. The `pepeunit_http_limits_total` counter reports each decision by group, reason, and outcome.

- The backend reads the IP from the TCP connection. It accepts `X-Real-IP` from the proxy specified by the `--trusted-proxy` startup flag.
- User and Unit limits use the identity in the verified JWT.
- The burst allowance is the request rate over two seconds, with a minimum of four requests for authentication.

:::tip
Measure capacity on a disposable instance in `observe` mode and point `test-load-rest` at the backend listener. `--rps` sets the total offered load, and `--duration` sets the steady measurement window after ramp-up. The report counts HTTP 429 and 503 separately and calculates latency percentiles from successful requests.
:::

| Setting | Default | Purpose |
| --- | --- | --- |
| `pu_http_limit_mode` | `enforce` | HTTP limiter mode |
| `pu_http_global_rps` | 2000 | Instance requests per second |
| `pu_http_anonymous_rps` | 30 | Requests per IP per second |
| `pu_http_agent_rps` | 60 | Requests per User or Unit per second |

Built-in safeguards bound concurrency, authentication and expensive requests, data size, background work, and outbound requests.

Set each rate to an integer from 1 to 100000 requests per second.

The [Nginx limits](/deployment/nginx#nginx-docker-compose) also apply on ingress and remain active in Backend `observe` mode.

## MQTT

Limits that [Backend](/deployment/dependencies/backend) sets in [EMQX](/deployment/dependencies/emqx) at startup, more in [How Backend configures EMQX](/deployment/dependencies/emqx#how-backend-configures-emqx).

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_mqtt_keepalive | 60 | 1..600 | `keepalive` period, in seconds
pu_mqtt_max_qos | 2 | 0..2 | Highest `QoS`
pu_mqtt_max_len_message_queue | 128 | 1..1024 | Length of a client's message queue
pu_mqtt_max_payload_size | 256 | 1..4096 | Maximum MQTT packet size, in KiB
pu_mqtt_max_topic_alias | 128 | 0..256 | Number of topic aliases
pu_mqtt_max_topic_levels | 5 | 5..32 | Number of topic levels
pu_mqtt_max_client_id_len | 512 | 1..1024 | Maximum length of `Client ID`
pu_mqtt_max_clients | 8192 | 1..65536 | How many clients can be connected
pu_mqtt_client_max_bytes_rate | 4MB/s | - | Traffic limit of one client. Use a number, a unit (`B`, `KB`, `MB`, `GB`) and a period (`s`, `m`, `h`), for example `500KB/m`
pu_mqtt_client_max_messages_rate | 30000/s | - | Message limit of one client. Use a number and a period (`s`, `m`, `h`)
pu_mqtt_max_client_connection_rate | 100/s | - | Limit of new connections. Same format

## DataPipe

Available when `pu_ff_datapipe_enable` is on. How [DataPipe](/deployment/dependencies/datapipe) works.

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_datapipe_buffer_flush_interval | 5 | 1..3600 | How often the buffer is written to [ClickHouse](/deployment/dependencies/clickhouse), in seconds
pu_datapipe_buffer_max_size | 1000 | 1..1000000 | Buffer size at which the write happens ahead of schedule
pu_datapipe_config_sync_interval | 60 | 1..86400 | How often pipelines are reread from the database, in seconds
pu_datapipe_default_last_value_enable | True | - | Enable `LastValue` for new custom IOs. Turning this on also fills missing DataPipe configurations on existing IOs
pu_datapipe_limit_unit_io_per_one_panel | 10 | 1..32 | Maximum `UnitIO` assignments per dashboard tile
pu_datapipe_nrecords_cleanup_interval | 3600 | 1..604800 | How often extra records of the `NRecords` policy are deleted, in seconds
pu_datapipe_mqtt_keepalive | 60 | 1..600 | Period of the connection check with [EMQX](/deployment/dependencies/emqx), in seconds

## Notifications

All signed-in users can access notifications. The instance controls batch size, text length and stream capacity. Each user can configure summaries, DataPipe alerts and Telegram delivery in their [profile settings](/user/alerts).

Version 1.7 has no global `pu_ff_notification_enable` switch. For a missed notification check personal preferences, the individual pipeline’s conditions and event delivery through `/api/v1/notifications/stream`.

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_notification_data_pipe_alert_batch | 100 | 1..1000 | How many pipeline notifications are processed at a time
pu_notification_small_text_limit | 48 | 1..96 | Length of the short notification text
pu_notification_stream_maxlen | 100 | 1..10000 | How many recent notifications are kept for the live feed

Telegram delivery settings are available when `pu_ff_telegram_bot_enable` is on.

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_notification_telegram_alert_text_limit | 4000 | 1..4096 | Length of the notification text in Telegram
pu_notification_telegram_instance_rate | 20 | 1..30 | Overall message rate limit of the bot across the whole instance
pu_notification_telegram_user_interval_seconds | 2 | 1..60 | Minimum interval between messages to one User, in seconds

## Telegram Bot

1. In `Settings` → `Telegram Bot` → `Connection`, save the bot token, link, and mode, then turn on `Bot on?`.
2. Enter a proxy URL only if the server connects to Telegram through a proxy.
3. After saving the flag, [restart the server](#applying-changes).
4. In `pooling` mode, the Backend log entry `Telegram polling started` confirms startup.

Setting | Default | Purpose
-- | -- | --
pu_telegram_token | empty | Bot token from `@BotFather`, like `123456:ABC-def`
pu_telegram_bot_mode | pooling | `pooling` uses an outbound connection to Telegram. `webhook` requires a publicly reachable HTTPS address
pu_telegram_bot_link | empty | Link to the bot, for example `https://t.me/bot`
pu_telegram_git_hash_length | 8 | Length of the short `git` hash in messages, 1..16
pu_telegram_proxy_url | empty | Proxy for requests to Telegram, for example `socks5://...`
pu_telegram_header_entity_length | 15 | Length of the entity title in messages, 1..64
pu_telegram_items_per_page | 7 | Records per list page in the bot, 1..20

### SOCKS handshake error

For a `SOCKS handshake` error, check the proxy scheme, host, port and connectivity from the Backend container.

- Supported schemes are `http`, `https`, `socks5` and `socks5h`.
- Inside a container `127.0.0.1` points to that container.
- If no proxy is needed, clear the field and restart the server.

### Bot commands

You can supply commands to `@BotFather` using `/setcommands`.

```text
repo - Repo
unit - Unit Actions
dashboard - Dashboard List url
peers - Peer List
alerts - Alerts and operation status
info - Instance Metrics
help - About Instance
control - Admin Operations
```

## Logs

Setting | Default | Values | Purpose
-- | -- | -- | --
pu_instance_log_format | json | json, plain | Log format of [Backend](/deployment/dependencies/backend) and [DataPipe](/deployment/dependencies/datapipe)
pu_instance_log_min_level | INFO | DEBUG, INFO, WARNING, ERROR, CRITICAL | Lowest level of messages that are recorded

:::warning
The daily error summary for [Admins](/development-pepeunit/mechanics/roles#admin) and the `Backend Aggregated Logs` panel in [Monitoring](/deployment/monitoring) read logs as `JSON`. If you use [Loki](/deployment/dependencies/loki), keep the `json` format.
:::
