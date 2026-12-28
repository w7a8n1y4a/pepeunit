# Instance settings

## Instance parameters

[Environment variables](/deployment/env-variables/backend) set addresses, keys, and connections at startup. Flags, limits, retention periods, and Telegram settings are stored in PostgreSQL and included in [backups](/deployment/docker/backup-update).

## Who changes them and how

The `Owner` opens `Federation` → the favorite instance → `Settings`. The form shows allowed ranges. REST provides `GET` and `PATCH /api/v1/instance/settings`. A fresh installation uses the defaults from the SQL migrations listed below.

## Applying changes

The server saves edits to PostgreSQL. Background tasks reread logging and pipeline settings. DataPipe restarts its processor when its runtime settings change. EMQX configuration and integrations started at launch are applied when the server instance restarts.

To restart the server, open `Federation` → the favorite instance → `Commands` → `Reboot`. After startup, the `Owner` receives the result in [notifications](/development-pepeunit/mechanics/operations).

## Flags

Setting | Default | What it enables
-- | -- | --
pu_ff_federation_enable | True | Federation: exchange of profiles and public repositories between peers
pu_ff_datapipe_enable | True | [DataPipe](/deployment/dependencies/datapipe) and its settings in the client
pu_ff_telegram_bot_enable | False | Telegram Bot. The bot cannot be enabled until the [connection fields](#telegram-bot) are filled in

## Instance

### Basic

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_instance_cipher_max_length | 1000000 | 100000..5000000 | Maximum length of the environment and Unit Storage contents, in characters
pu_instance_http_connect_timeout | 15.0 | 1..60 | Connection timeout for outgoing `HTTP` requests, in seconds
pu_instance_http_timeout | 30.0 | 1..120 | Overall timeout for outgoing `HTTP` requests, in seconds
pu_instance_max_pagination_size | 100 | 1..500 | Maximum number of records on a list page
pu_instance_max_state_size | 4096 | 4096..65536 | Maximum size of another instance's response, in bytes. Larger responses are rejected
pu_instance_retention_days | 60 | 1..120 | After how many days without a response a `Peer` (another instance of the network) is deleted

### Users

Setting | Default | Range | Purpose
-- | -- | -- | --
pu_instance_user_max_count | 1024 | 1..1000000 | How many Users the instance can have
pu_instance_user_auth_token_expiration | 2678400 | 600..11059200 | Lifetime of an authorization token, in seconds (31 days by default)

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
pu_instance_github_token_pat | empty | `GitHub` token for read-only access to public repositories. Raises the download limit from 60 to 5000 requests per hour

Fill in both fields or leave both empty. Use the eye icon to show or hide the token.

Check token sends the current PAT directly to GitHub. On success, the client shows the account login and the remaining request quota when GitHub provides it. Checking the token does not save changes. Choose Save to apply the new PAT to the instance.

## Resources

The resource history shows CPU and memory usage for the whole Linux VM or machine. Memory usage is `MemTotal - MemAvailable`, which treats reclaimable cache as available memory. Network usage combines the incoming and outgoing bytes on the selected external interfaces. The history also includes database sizes relative to their limits.

`GET /api/v1/instance/resources` takes `start_datetime` and `end_datetime` and returns requested samples from the last 90 days. Monthly traffic has a separate `GET /api/v1/instance/traffic` endpoint.

The Owner's **Dashboard → Limits** tab shows monthly traffic and current PostgreSQL and ClickHouse usage against the configured limits. `GET /api/v1/instance/storage` reads the current database sizes and limits in bytes.

| Setting | Default | Purpose |
| --- | --- | --- |
| `pu_instance_pg_size_limit` | `1073741824` | PostgreSQL database size in bytes |
| `pu_instance_cc_size_limit` | `1073741824` | ClickHouse database size in bytes |
| `pu_instance_network_speed_limit` | `16777216` | Combined ingress and egress in bytes per second |
| `pu_instance_network_monthly_traffic_limit` | `3298534883328` | Monthly traffic volume in bytes |
| `pu_instance_network_traffic_reset_day` | `1` | First day of the monthly traffic period, from 1 to 31 |
| `pu_instance_network_interfaces` | Empty | Comma-separated host interface names, for example `eth0,eth1`. Up to 512 characters |

The first four values are positive integers up to `9223372036854775807`. The server uses them to calculate usage and generate [notifications](/user/alerts). The monthly period starts at midnight UTC on the selected day or on the last day of a shorter month. The monthly volume is estimated from sampled minutes. See [monitoring](/deployment/monitoring) for metric sources.

The `Owner` can change **Network interfaces** under **Dashboard → Limits → Edit limits**. The server reads the setting from PostgreSQL on each sample. When the selected interfaces change, the first reading establishes the new baseline and the following reading provides the next traffic sample.

An empty setting enables automatic selection from the lowest-metric usable default routes for IPv4 and IPv6. Each interface is counted once. Set the list explicitly if a VPN, multiple uplinks, or bridges change where external traffic passes. Select interfaces at a single network layer to avoid counting the same traffic twice. The counters include all traffic on the selected interfaces, including LAN traffic.

## REST

The instance Owner edits these settings under **Instance → REST limits**. The server applies them on restart.

In `observe` mode, requests beyond the HTTP rate and concurrency limits proceed. In `enforce` mode, exceeding the request rate returns `429` with `Retry-After`, and running out of slots returns `503`. Body, download, history, background operation, and outbound request limits apply in both modes. The `pepeunit_http_limits_total` counter reports each decision by group, reason, and outcome.

The backend reads the IP from the TCP connection. It accepts `X-Real-IP` from the proxy specified by the `--trusted-proxy` startup flag. User and Unit limits use the identity in the verified JWT. The burst allowance is the request rate over two seconds, with a minimum of four requests for authentication.

Measure capacity on a disposable instance in `observe` mode and point `test-load-rest` at the backend listener. `--rps` sets the total offered load, and `--duration` sets the steady measurement window after ramp-up. The report counts HTTP 429 and 503 separately and calculates latency percentiles from successful requests.

| Setting | Default | Purpose |
| --- | --- | --- |
| `pu_http_limit_mode` | `enforce` | HTTP limiter mode |
| `pu_http_global_rps` | 2000 | Instance requests per second |
| `pu_http_anonymous_rps` | 30 | Requests per IP per second |
| `pu_http_agent_rps` | 60 | Requests per User or Unit per second |

Built-in safeguards bound concurrency, authentication and expensive requests, data size, background work, and outbound requests.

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
pu_mqtt_client_max_bytes_rate | 4MB/s | - | Traffic limit of one client. Format: a number, a unit (`B`, `KB`, `MB`, `GB`) and a period (`s`, `m`, `h`), for example `500KB/m`
pu_mqtt_client_max_messages_rate | 30000/s | - | Message limit of one client. Format: a number and a period (`s`, `m`, `h`)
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

In `Settings` → `Telegram Bot` → `Connection`, save the bot token, link, and mode, then turn on `Bot on?`. Enter a proxy URL only if the server connects to Telegram through a proxy. After saving the flag, [restart the server](#applying-changes). In `pooling` mode, the Backend log entry `Telegram polling started` confirms startup.

Setting | Default | Purpose
-- | -- | --
pu_telegram_token | empty | Bot token from `@BotFather`, like `123456:ABC-def`
pu_telegram_bot_mode | pooling | `pooling` needs neither your own domain nor `https`, only the server's access to the internet. `webhook` is faster, but needs `https` and your own domain
pu_telegram_bot_link | empty | Link to the bot, for example `https://t.me/bot`
pu_telegram_git_hash_length | 8 | Length of the short `git` hash in messages, 1..16
pu_telegram_proxy_url | empty | Proxy for requests to Telegram, for example `socks5://...`
pu_telegram_header_entity_length | 15 | Length of the entity title in messages, 1..64
pu_telegram_items_per_page | 7 | Records per list page in the bot, 1..20

Command list for `@BotFather` (`/setcommands`):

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
