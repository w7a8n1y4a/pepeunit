# Billing tables

[Settings and charge calculation](/roadmap/monetisation)

Existing tables list only the fields to add (**+**). New tables list all fields. **?** allows NULL. All other fields are required. Times are UTC, monetary amounts are integer wei and sizes are in bytes. 1 GB = 10⁹ bytes.

| Database | Table | Action |
|---|---|---|
| ClickHouse | `instance_resources_samples` | Change |
| ClickHouse | `unit_io_resources_aggregation` | Change |
| ClickHouse | `unit_io_storage_hours` | Add |
| PostgreSQL | `instance_settings` | Change |
| PostgreSQL | `users` | Change |
| PostgreSQL | `billing_rate_hours` | Add |
| PostgreSQL | `billing_user_hours` | Add |
| PostgreSQL | `billing_eth_deposits` | Add |

`Calibration` uses the existing `operation_tasks` and `notifications` columns. The task records status and results. Settings retain the last successful Q and its date.

## instance_resources_samples

Change in ClickHouse. One sample per minute. Retain the samples for 90 days.

| Field | Type | Purpose |
|---|---|---|
| **+** `network_rx_bytes_per_second` | Float64 | Mean inbound rate for the minute, bytes/s |
| **+** `network_tx_bytes_per_second` | Float64 | Mean outbound rate for the minute, bytes/s |
| **+** `pu_instance_network_monthly_traffic_limit` | UInt64 | Monthly byte limit at sample time. Derive monthly usage from minute samples |
| **+** `pu_instance_network_traffic_reset_day` | UInt8 | Billing month start day at sample time |
| **+** `pg_used_bytes` | UInt64 | Bytes used by PostgreSQL |
| **+** `cc_used_bytes` | UInt64 | Bytes used by ClickHouse |
| **+** `pu_instance_pg_size_limit` | UInt64 | PostgreSQL byte limit at sample time |
| **+** `pu_instance_cc_size_limit` | UInt64 | ClickHouse byte limit at sample time |
| **+** `is_calibration` | UInt8 | 1 for a test sample. Exclude it from k and monthly traffic calculations |

## unit_io_resources_aggregation

Change in ClickHouse. Sum counters by UnitIO, payer and hour start. Retain 90 days of history.

| Field | Type | Purpose |
|---|---|---|
| **+** `user_uuid` | UUID | Payer at delivery time |
| **+** `local_in` | UInt64 | Local incoming messages, 1× |
| **+** `local_out` | UInt64 | Local outgoing messages, 1× |
| **+** `external_in` | UInt64 | External incoming messages, 2× |
| **+** `external_out` | UInt64 | External outgoing messages, 2× |

## unit_io_storage_hours

Add to ClickHouse. One snapshot per UnitIO and payer at hour close. Store separately so ClickHouse does not sum snapshots when merging counters.

| Field | Type | Purpose |
|---|---|---|
| `start_window_datetime` | DateTime | Start of the billing hour |
| `unit_io_uuid` | UUID | UnitIO covered by the snapshot |
| `user_uuid` | UUID | Payer at snapshot time |
| `stored_bytes` | UInt64 | Closing bytes across both databases, including hours without messages |

## billing_rate_hours

Add to PostgreSQL. Capture the inputs for M and D at hour start so that historical charges can be reproduced without current settings. Keep rates unrounded until the final charge.

| Field | Type | Purpose |
|---|---|---|
| `hour_utc` | timestamptz | Key — hour start |
| `resource_price_wei` | numeric | Daily price P for 1% of a resource at hour start |
| `daily_bonus_wei` | numeric | Daily bonus F at hour start |
| `calibrated_ops_per_second` | numeric | Throughput Q in effect |
| `storage_capacity_bytes` | bigint | Sum of both database limits. Divide by 10⁹ to get V |
| `minute_multipliers` | numeric[] | 60 slots in minute order. Missing and calibration minutes are NULL. K is the mean of valid k values |

## billing_user_hours

Add to PostgreSQL. One row per user per hour. Check the cap, insert the row and deduct the bonus in one transaction. Closing the same hour again cannot trigger a second charge. Sum `bonus_debit_wei + main_debit_wei` by user and UTC date of `hour_utc`.

| Field | Type | Purpose |
|---|---|---|
| `user_uuid` | uuid | Payer. First part of the composite key |
| `hour_utc` | timestamptz | Hour start. Second part of the key and reference to the hourly rate |
| `weighted_messages` | bigint | N across all UnitIOs including the 2× weight |
| `stored_bytes` | bigint | Sum of the user’s UnitIO snapshots at hour close, in bytes |
| `calculated_wei` | numeric | Rounded charge before applying the daily cap and checking available balances |
| `effective_daily_limit_wei` | numeric | Combined daily cap L in effect at charge time, including in “Bonus only” mode |
| `bonus_debit_wei` | numeric | Amount deducted from the bonus balance |
| `main_debit_wei` | numeric | Amount deducted from the main balance |

## billing_eth_deposits

Add to PostgreSQL. One confirmed ETH transfer to the instance wallet. Record the credited account when booking the transfer.

| Field | Type | Purpose |
|---|---|---|
| `chain_id` | bigint | Network ID. First part of the unique transfer key |
| `tx_hash` | text | Transaction hash. Second part of the unique transfer key |
| `block_number` | bigint | Block number |
| `block_hash` | text | Block hash |
| `from_address` | text | Sender wallet address |
| `to_address` | text | Instance wallet address |
| `amount_wei` | numeric | Transfer amount in wei |
| `confirmed_at` | timestamptz | Transfer confirmation time |
| `user_uuid`? | uuid | Credited account. Unassigned transfers do not count toward a balance |

## users

Change in PostgreSQL. Calculate the main balance as credited deposits minus total `main_debit_wei`.

| Field | Type | Purpose |
|---|---|---|
| **+** `eth_address`? | text | Unique Ethereum address verified by signature |
| **+** `eth_bound_at`? | timestamptz | Time of wallet ownership verification |
| **+** `bonus_balance_wei` | numeric | Remaining bonus in wei |
| **+** `is_billing_bonus_only` | boolean | When true, only the bonus balance can be charged. Defaults to true |
| **+** `billing_daily_limit_wei` | numeric | Combined cap L ≥ 0 for both balances per UTC day. Initially set to F. Only the user can change it afterward |

## instance_settings

Change in PostgreSQL. The calculator derives M and D from P, Q and V. There are no separate settings for M and D.

| Field | Type | Purpose |
|---|---|---|
| **+** `pu_ff_billing_enable` | boolean | Enables billing. Off by default |
| **+** `pu_ff_registration_enable` | boolean | Allows new account registration. On by default |
| **+** `pu_billing_resource_price` | numeric | Daily price P for 1% of one resource at K = 1. Billing requires P > 0 |
| **+** `pu_billing_daily_bonus_credits` | numeric | F ≥ 0. Shared daily bonus for messages and storage |
| **+** `pu_billing_calibrated_ops_per_second`? | numeric | Throughput Q in UnitIO operations/s. NULL until calibration succeeds. Read-only |
| **+** `pu_billing_calibrated_at`? | timestamptz | Time of the last successful calibration. NULL until then. Read-only |
| **+** `pu_billing_eth_address`? | text | Instance wallet address. Required when billing is enabled |
| **+** `pu_billing_eth_rpc_urls` | text[] | Ethereum RPC endpoints. Billing requires at least one node. Three by default |
