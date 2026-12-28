# Operations and notifications

## Operations

The server records the start time and `Running` status in `OperationTask`. When the job finishes, the initiator receives one notification with status `Success` or `Error`. Its type matches the operation type.

| Type | Initiator | Effect |
| --- | --- | --- |
| `ExportAccount` | User | Exports an [account archive](/user/account). On success, the notification contains the complete key in the `Result` row. The task log omits the key |
| `ImportAccount` | User | Imports an archive and reports what was restored or why the import failed |
| `UpdateRepo` | User with Repo access | Syncs one repository |
| `UpdateAllRepos` | `Admin` | Syncs the instance's repositories |
| `UpdateAllUnitsFirmware` | `Admin` | Updates Units with automatic updates enabled |
| `ScanPeer`, `ScanAllPeers` | `Admin` | Polls one neighbor or trusted [peers](/development-pepeunit/mechanics/federation) |
| `IntegrationTests` | `Owner` | Runs [API E2E](/development-pepeunit/tests/integration-test) on the configured test instance |
| `RebootInstance` | `Owner` | Restarts the server and reports the result after startup |

Global operations are under `Federation` → favorite instance → `Manage instance` → `Commands`. Rebooting and running tests require the `Owner` role. Scheduled checks use the same [repository and firmware](/development-pepeunit/mechanics/update-system) workflows.

## Notifications

The recipient lists messages through `GET /notifications`. `GET /notifications/stream` delivers new records as SSE. Use `PATCH /notifications/{uuid}/read` or `PATCH /notifications/read` to mark records as read.

| Type | Recipient and contents |
| --- | --- |
| `InstanceDailyState` | `Admin` and `Owner`, up to three most frequent server error groups in Loki over the last 24 hours |
| `UnitDailySummary` | Unit creator, up to ten of their Units with the highest error counts over the last 24 hours |
| `DataPipeAlert` | Unit creator, match of a [DataPipe rule](/user/datapipe/datapipe#alerts) |
| `InstanceResourceLimit` | `Owner`, when CPU or RAM usage exceeds 90%, or network speed, PostgreSQL size or ClickHouse size exceeds 90% of its configured limit. Network and database alerts include the current value and limit. The server checks every minute and combines all excesses into one alert at most every 15 minutes |
| `FirmwareUpdateFailed` | Unit creator, when an automatic update command fails to send or the Unit fails to confirm the version in time |
| `FederationLink` | The input owner receives a link proposal, and the output owner receives confirmation when the link becomes active |
| `FederationKeyMismatch` | `Owner`, when a peer's key differs from the stored key. At most once an hour per address |
| Operation types | Initiator of the operation, job status and result |

The server creates each daily summary only if at least one relevant error occurred in the last 24 hours. Units with no errors are omitted.

The server writes new notifications in the recipient's profile language (`language` is `ru` or `en` and defaults to `en`). Existing messages keep their original text when the user changes languages. For `FederationLink` notifications, read `data.status` (`Pending` or `Active`) in both the notification list and the SSE stream.

### Notification settings

Under `Account` → `Settings` → `Notifications`, configure summaries, UTC time, DataPipe alerts, and Telegram delivery. The user who started an operation receives its result even when summaries and the Telegram bot are off. [Notifications screen](/user/alerts).
