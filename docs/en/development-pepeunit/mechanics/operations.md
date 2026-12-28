# Operations and notifications

## Operations

Starting a background operation returns `204`. The Backend records an `OperationTask` with `Running`, `Success`, or `Error` status, timestamps, and a result. The initiator gets a notification when the job finishes.

| Type | Initiator | Effect |
| --- | --- | --- |
| `UpdateRepo` | User with Repo access | Syncs one repository |
| `UpdateAllRepos` | `Admin` | Syncs the instance's repositories |
| `UpdateAllUnitsFirmware` | `Admin` | Updates Units with automatic updates enabled |
| `ScanPeer`, `ScanAllPeers` | `Admin` | Polls one neighbor or trusted [peers](/development-pepeunit/mechanics/federation) |
| `IntegrationTests` | `Admin` | Runs [API E2E](/development-pepeunit/tests/integration-test) on the configured test instance |
| `RebootInstance` | `Owner` | Restarts the server and reports the result after startup |

Global operations are under `Network` → favorite instance → `Manage instance` → `Commands`. Reboot requires the `Owner` role. Scheduled checks use the same [repository and firmware](/development-pepeunit/mechanics/update-system) workflows.

## Notifications

The recipient lists messages through `GET /notifications`. `GET /notifications/stream` delivers new records as SSE. Use `PATCH /notifications/{uuid}/read` or `PATCH /notifications/read` to mark records as read.

| Type | Recipient and contents |
| --- | --- |
| `InstanceDailyState` | `Admin` and `Owner`, a Backend error summary from Loki |
| `UnitDailySummary` | Unit creator, per-Unit daily error counts |
| `DataPipeAlert` | Unit creator, match of a [DataPipe rule](/user/datapipe/datapipe#alerts) |
| `InstanceResourceLimit` | `Owner`, for CPU, RAM, network speed, or database usage above 90% of the relevant limit. The server samples once a minute and creates alerts at most every 15 minutes |
| Operation types | Initiator of the operation, job status and result |

### Notification settings

Under `Account` → `Settings` → `Notifications`, configure summaries, UTC time, DataPipe alerts, and Telegram delivery. The user who started an operation receives its result even when summaries and the Telegram bot are off. [Notifications screen](/user/alerts).
