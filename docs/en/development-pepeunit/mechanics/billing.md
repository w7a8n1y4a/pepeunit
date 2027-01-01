# Billing and cost formulas

Each instance counts a user's messages over each UTC hour and measures the data the user still stores at the end of that hour. Together these determine the **calculated cost**. The **actual debit** also depends on the daily limit, remaining bonus and permission to spend from the main balance.

Open `Wallet → History` in your [account](/user/account) and select an hour in the debit history. The owner sets prices under [Monetization → Billing](/deployment/instance-settings#limits-and-billing). The [REST API](/development-pepeunit/mechanics/api#billing) describes requests and deposit processing.

## What counts towards the cost

### UnitIO messages

The server groups counters by user and hour. Both ends of a transfer count. A local input or output has a weight of 1. An input or output across instances has a weight of 2.

`N = local_in + local_out + 2 × (external_in + external_out)`

- Local delivery to two inputs counts as two successful outputs for the sender and one input for each recipient. If one user owns all three topics, the server counts 4 weighted messages for that user.
- A regular output without links also counts as one message. For a selected link, the server counts delivery along the chosen route.
- For a [federated link](/development-pepeunit/mechanics/federation), the sending instance counts the output on successful delivery. The receiving instance counts the processed external input. Each instance has its own rates and balances.

In the calculator, add up incoming and outgoing messages separately for the two types of connection. Enter the raw counts. The client applies the external message weight.

### Storage

`B` is the sum of the user's UnitIO data in bytes at the close of the hour. It includes the sizes of `state` values in PostgreSQL and stored [DataPipe](/user/datapipe/datapipe) data in ClickHouse. The server counts retained last values recorded before the cutoff, window entries still valid at the cutoff and aggregates for completed windows.

If 100 MiB remain in storage for three hours without any changes, each of those hours counts 100 MiB. If 80 MiB remain at the next cutoff, the charge for that hour covers 80 MiB. Storage costs can accrue even when there are no messages.

The calculator accepts MiB, while the published rate uses GB. `1 MiB = 1,048,576 bytes`, `1 GB = 1,000,000,000 bytes`. Indexes and other database overhead can affect overall disk load. They are excluded from the user's `B`.

## Instance rates

| Parameter | Meaning |
| --- | --- |
| `P` | Base daily price of 1% of a resource, `pu_billing_resource_price` |
| `Q` | Throughput in UnitIO operations per second, `pu_billing_calibrated_ops_per_second` |
| `C` | Combined capacity in bytes, `pu_instance_pg_size_limit + pu_instance_cc_size_limit` |
| `K` | Mean of the minute load multipliers for the billed hour |
| `F` | Daily bonus top-up level, `pu_billing_daily_bonus_credits` |

The server stores amounts in whole wei. `1 ETH = 1,000,000,000 Gwei`, `1 Gwei = 1,000,000,000 wei`. Changing units in the client only affects the display.

### How calibration determines Q

The owner starts calibration on an instance with DataPipe enabled. During calibration the server processes messages only for the test user. Schedule a maintenance window. Billing excludes the test messages and calibration samples.

The server sends traffic through MQTT routes in five-second stages. The initial rate is capped at 1,000 messages per second and the MQTT rate limit. After successful stages the rate doubles up to the cap. After a failure the server narrows the range between passing and failing rates.

For a stage to pass, MQTT must deliver on time, UnitIO must process every message and DataPipe must confirm the writes. CPU, RAM and network speed usage must each stay at or below 70%. Each test message passes through an output and an input. As a result, `Q = 2 × highest passing message rate`. A rate of 2,560 messages per second gives 5,120 UnitIO operations per second. A run that produces no new result leaves the previous value in place.

### How load affects the price

Each minute the server measures CPU and RAM usage as percentages and computes two other metrics using the limits in effect at the time of the sample.

- `Network = 100 × max((RX + TX) / speed limit, forecast traffic / traffic limit)`. The forecast multiplies the mean combined speed sampled since the start of the monthly period by the full length of that period in seconds. The reset day determines when the period starts in UTC. If the month lacks that day, the period starts on the last day of the month.
- `Disk = 100 × (PostgreSQL bytes used + ClickHouse bytes used) / C`.

For each minute with a valid sample, the server averages each of the four metrics separately over the last 10 minutes, including the current minute. The window can start in the previous hour. Let `U` be the largest of these four averages, expressed as a percentage.

1. `x = min(1, max(0, (U − 70) / 20))`.
2. The minute multiplier is `k = 32^(x²)`. The server saves it to 12 decimal places.
3. `K = sum of k / number of minutes with k`. Saved multipliers take priority. At the close of the hour the server tries to reconstruct missing values from the sample history. Any remaining gaps are excluded from the mean.

| Mean load of the busiest resource | Minute multiplier |
| --- | --- |
| At or below 70% | ×1 |
| 75% | ≈ ×1.24 |
| 80% | ≈ ×2.38 |
| 85% | ≈ ×7.03 |
| At or above 90% | ×32 |

If the entire hour has no valid multiplier, its calculated cost is zero. No rates are available for that hour. A missing rate in the federation table does not by itself mean that billing is off.

## Formulas and worked example

The hourly processing capacity is `3,600 × Q` operations. The server adds the shares of message and storage capacity, expressed as percentages. The same load multiplier applies to both.

- `Message share (%) = 100 × N / (3,600 × Q)`
- `Storage share (%) = 100 × B / C`
- `Hourly cost = (P / 24) × K × (message share in % + storage share in %)`

The two rates published for the last closed hour offer another way to calculate the cost. They already include the load multiplier.

| Rate | Formula |
| --- | --- |
| Per 3,600 weighted messages | `M = 100 × P × K / (24 × Q)` |
| Per GB stored for an hour | `S = 100 × P × K × 1,000,000,000 / (24 × C)` |

`Hourly cost = M × N / 3,600 + S × B / 1,000,000,000`.

The server adds the two components at full precision and rounds the total once to the nearest whole wei. Exact halves round down. For example, 5.5 wei becomes 5 wei and 5.51 wei becomes 6 wei.

### A day costing 240 Gwei

Suppose `P = 2,400 Gwei`, `Q = 1,000`, `C = 100 GB` and `K = 1`. This gives `M = 10 Gwei` and `S = 100 Gwei`.

| Usage in one hour | Calculation | Cost |
| --- | --- | --- |
| 1,400 local and 200 external messages | `N = 1,400 + 2 × 200 = 1,800` | 5 Gwei |
| 50,000,000 bytes at hour end | `B / 1,000,000,000 = 0.05` | 5 Gwei |
| Total | `5 + 5` | 10 Gwei |

To reproduce the example at these rates, enter `1400`, `200` and `47.6837158` MiB in the calculator. Over 24 identical hours the total is 240 Gwei. With `F = 240 Gwei`, the daily bonus covers the cost exactly. If `K = 2` for all 24 hours, the calculated cost rises to 480 Gwei. Whether the instance can debit the additional 240 Gwei depends on personal settings and available funds.

## Order of debits and limits

1. Available funds are checked as soon as billing is enabled. The first billable hour starts at the next UTC hour boundary. If billing is enabled at 14:20, the first interval runs from 15:00 to 16:00. The server records `P`, `Q` and `C` when it opens the hour.
2. At the close of the hour the server saves a storage snapshot, sums the messages and calculates the cost. It processes pending hours in chronological order. Each user can be charged only once for a given hour.
3. Let `L` be the personal daily limit at settlement and `D` the actual debits from both balances for the same UTC day. Then `R = max(0, L − D)` and `A = min(hourly cost, R)`.
4. The bonus debit is `X = min(A, max(0, remaining bonus))`. In `Bonus only` mode the main debit is `Y = 0`. Otherwise `Y = min(A − X, main balance)`. The actual debit `X + Y` can be smaller than the calculated cost. The unpaid difference does not carry over as debt.
5. Once the previous day closes, the server tops up the bonus balance to `max(remaining bonus, F)` for the new UTC day. A balance of 40 Gwei with `F = 240 Gwei` becomes 240 Gwei. A balance of 300 Gwei stays at 300 Gwei. The owner can grant bonuses manually or deduct more than the current balance. A negative bonus balance provides zero spendable bonuses. The daily top-up rule still applies.

For example, if a user has spent 250 Gwei of a 300 Gwei daily limit, the instance can debit up to 50 Gwei for an hour costing 80 Gwei. With a remaining bonus of 20 Gwei and a sufficient main balance, the two debits are 20 and 30 Gwei respectively. With `Bonus only` enabled, the debit is 20 Gwei.

The default mode is `Bonus only` and the initial limit equals `F`. A zero limit blocks spending. The user sets the limit independently of the bonus. The server switches all users back to `Bonus only` if `P` rises, the ratio `P / C` rises, `F` falls, or a new calibration lowers `Q`.

When the limit is exhausted or no spendable funds remain, the server pauses UnitIO message processing. Sending via REST can return `BILLING_PAUSED` (`495126`). Stored data still counts. Resuming requires both room under the daily limit and funds the user allows the instance to spend. Turning billing off lifts this restriction and closes open hours without further debits. Balances and history are preserved.

## Why the estimate can differ from history

- **User estimates** use rates published for the last closed hour. Until both rates are published, estimates use the current base rates with `K = 1`. The client uses the underlying rates even if a card shows a rounded number. The daily estimate multiplies the rounded hourly cost by 24 at constant load. The amount beyond the bonus is `max(0, estimate − F)`.
- **Owner estimates** compare saved and proposed settings using samples from the last 10 minutes. With no samples, the example uses `K = 1`. In `What the bonus covers`, a bonus devoted entirely to messages covers about `F / (24 × M)` weighted messages per second. A bonus devoted to storage covers about `F / (24 × S)` GB. An even split assigns half of the bonus to each resource.
- **Yesterday's estimate** uses the previous UTC day's usage and hourly multipliers reconstructed from historical samples. The client recalculates each hour at the selected rates and totals the costs for each user. It displays how many users stayed within `F` and the total excess. Personal limits and actual balances are excluded.
- **Debit history** shows the actual outcome. In `GET /billing/hours`, compare `calculated_wei` with `bonus_debit_wei + main_debit_wei` and check the applied limit `effective_daily_limit_wei`. Use `weighted_messages` and `stored_bytes` to verify usage.
