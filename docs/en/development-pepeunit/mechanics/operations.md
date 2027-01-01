# Operations and notifications

## Operations

1. The server records the start time and `Running` status in `OperationTask`.
2. When the task finishes, the initiator receives one notification with the result, `Success` or `Error`. The notification type matches the operation type.

| Type | Initiator | Effect |
| --- | --- | --- |
| `ExportAccount` | User | Exports an [account archive](/user/account). On success, the notification contains the complete key in the `Result` row. The task log omits the key |
| `ImportAccount` | User | Imports an archive and reports what was restored or why the import failed |
| `UpdateRepo` | User with Repo access | Syncs one repository |
| `UpdateAllRepos` | `Admin` | Syncs the instance's repositories |
| `UpdateAllUnitsFirmware` | `Admin` | Updates Units with automatic updates enabled |
| `ScanPeer`, `ScanAllPeers` | `Admin` | Polls one neighbor or trusted [peers](/development-pepeunit/mechanics/federation) |
| `IntegrationTests` | `Owner` | Runs [API E2E](/development-pepeunit/tests/integration-test) on the configured test instance |
| `Calibration` | `Owner` | Measures UnitIO throughput. The [report](/deployment/instance-settings#calibration) shows the achieved rate, steps and stop reason |
| `RebootInstance` | `Owner` | Restarts the server and reports the result after startup |

Most global operations are under `Federation` → favorite instance → `Manage instance` → `Commands`.

- Start calibration under `Monetization → Calibration`. See the [billing API](/development-pepeunit/mechanics/api#billing) for details.
- Rebooting and running tests require the `Owner` role.
- Scheduled checks use the same [repository and firmware](/development-pepeunit/mechanics/update-system) workflows.

## Notifications

- The recipient lists messages through `GET /notifications`.
- `GET /notifications/stream` delivers new records as SSE.
- Use `PATCH /notifications/{uuid}/read` or `PATCH /notifications/read` to mark records as read.

| Type | Recipient and contents |
| --- | --- |
| `OwnerAnnouncement` | All active users on the instance. The owner provides the announcement text and can send it even when billing is off |
| `InstanceDailyState` | `Admin` and `Owner`, up to three most frequent server error groups in Loki over the last 24 hours |
| `UnitDailySummary` | Unit creator, up to ten of their Units with the highest error counts over the last 24 hours |
| `DataPipeAlert` | Unit creator, match of a [DataPipe rule](/user/datapipe/datapipe#alerts) |
| `InstanceResourceLimit` | `Owner`, when CPU or RAM usage exceeds 90%, or network speed, PostgreSQL size or ClickHouse size exceeds 90% of its configured limit. Network and database alerts include the current value and limit. The server checks every minute and combines all excesses into one alert at most every 15 minutes |
| `FirmwareUpdateFailed` | Unit creator, when an automatic update command fails to send or the Unit fails to confirm the version in time |
| `FederationLink` | The other Unit’s owner receives the `Pending` proposal. The proposer receives `Active` confirmation when the link is activated |
| `FederationPending` | Only an active `Owner`, when the peer first moves from `New` to `Pending`. Repeated checks and revoking trust do not trigger this notice |
| `FederationKeyMismatch` | `Owner`, when a peer's key differs from the stored key. At most once an hour per address |
| Operation types | Initiator of the operation, job status and result |

The server creates each daily summary only if at least one relevant error occurred in the last 24 hours. Units with no errors are omitted.

### Language and link status

- The server writes new notifications in the recipient's profile language (`language` is `ru` or `en` and defaults to `en`).
- Existing messages keep their original text when the user changes languages.
- For `FederationLink` notifications, read `data.status` (`Pending` or `Active`) in both the notification list and the SSE stream.
- Use `data.repository_uuid` to open the repository from an `UpdateRepo` notification. The URL in `data.repository_url` excludes credentials.
- In `ScanPeer`, `data.peer_uuid` identifies the peer. The `data.url` field is empty for a peer without a public address. The `data.instance_key_hash` field may be empty before key verification.
- Older scan and synchronization notifications may omit `data`.

### Notification settings

Open `Account` → `Settings` → `Notifications`.

- Choose a UTC time for summaries.
- Enable DataPipe alerts to receive notifications when rules trigger.
- Link your chat and opt in to receive copies in Telegram.

The initiator can still read results on the [notifications screen](/user/alerts) when summaries and the Telegram bot are off.

## Tracking the result

1. Check the API response after submitting a command. Long operations continue in the background. The server sends no separate start notification.
2. Wait for `GET /notifications/stream` or read `GET /notifications`. Reload the list after a stream interruption. Fetch a single message with `GET /notifications/{uuid}`.
3. Check the status and result row. For an import failure, look for the affected repository, tag, release file, or invalid object. For `IntegrationTests`, open the full [API E2E report](/development-pepeunit/tests/integration-test).
4. Mark one message as read with `PATCH /notifications/{uuid}/read` or all with `PATCH /notifications/read`. Delivery preferences live at `/notifications/settings`.

In 1.8, notifications are always available. The `pu_ff_telegram_bot_enable` flag controls the bot. Telegram copies also require a linked chat and the recipient's delivery preference.
