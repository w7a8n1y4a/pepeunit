# Monetization for instance holders

Monetization proposal. Version 1.6 provides [resource usage and limits](/deployment/instance-settings#resources).

## Main points

1. Enabled and disabled with a flag
1. Monetization based on cryptocurrencies and the instance's Ethereum wallet
1. The money goes to the holder of the Instance on which monetization is enabled
1. 100% unit test coverage for code that handles money
1. 100% integration test coverage for code that handles money

## Why is monetization needed at all?

Monetization is the only way that is fair to users to give them access to the limited resources of instances. It should be understood as a publicly known rule by which Unit are disabled when Instances are overloaded.

Users will also be able to bring their Unit back into operation according to publicly known rules. The money from monetization goes to Instance holders, giving them a financial cushion for running their instances.

The more popular an instance is, the harder it is to maintain, and the more funds the person maintaining it needs.

## Monetization mechanism

### 1. Owner screen

The instance sets its rates locally. **Limits and billing** puts all settings and the calculator on one screen. Money fields accept ETH or Gwei. The server stores integer wei. 1 ETH = 10⁹ Gwei = 10¹⁸ wei. In this proposal, P replaces the earlier USDT revenue example.

| Parameter | Owner setting |
|---|---|
| `pu_ff_billing_enable` | Enables billing. Off by default |
| `pu_ff_registration_enable` | Allows new account registration. On by default |
| **P** · `pu_billing_resource_price` | Daily price for 1% of UnitIO throughput **or** 1% of storage capacity at K = 1. The two shares add up |
| **F** · `pu_billing_daily_bonus_credits` | Daily top-up target for the shared messaging and storage bonus |
| `pu_billing_eth_address` | Instance wallet address. Required when billing is enabled |
| `pu_billing_eth_rpc_urls` | Ethereum RPC endpoints. Billing requires at least one node. Three by default |
| `pu_instance_network_interfaces` | Comma-separated interface names. Leave empty for automatic selection |
| `pu_instance_network_speed_limit` | Combined RX + TX limit in bytes/s |
| `pu_instance_network_monthly_traffic_limit` | Traffic limit in bytes per billing month |
| `pu_instance_network_traffic_reset_day` | First day of the billing month (1–31 at 00:00 UTC) |
| `pu_instance_pg_size_limit` | PostgreSQL limit in bytes |
| `pu_instance_cc_size_limit` | ClickHouse limit in bytes. Divide shared physical capacity between the databases without counting it twice |

### 2. Capacity and rates

**Q** is sustained successful UnitIO operations per second. The Owner runs the `Calibration` [operation](/development-pepeunit/mechanics/operations) before first enabling billing and after hardware changes. Pause user Units for the test without changing their statuses.

An external [MQTT load generator](/development-pepeunit/tests/load-test) increases traffic in steps, including delivery and DataPipe writes. Take the highest stable step without losses or queue growth where CPU, RAM and channel utilization each stay at or below 70%. Count successful inputs and outputs in the same units as N. Show Q and the test date. If the test fails, retain the previous Q and resume user Units.

| Quantity | Calculation |
|---|---|
| V — capacity in GB | (PostgreSQL limit + ClickHouse limit) / 10⁹ |
| M — price for 3,600 local messages | P × 100 / (24 × Q) |
| D — price for 1 GB at hour close | P × 100 / (24 × V) |

Fix P, Q and V at the start of each UTC hour. Paid operation requires a calibration result and positive P, Q and V. F may be zero and does not affect rates.

### 3. Load multiplier

| Minute sample | Utilization in percent |
|---|---|
| CPU | Share of busy CPU time |
| RAM | 100 × (total RAM − available RAM) / total RAM |
| Channel | 100 × (RX + TX in bytes/s) / speed limit |
| Traffic forecast | 100 × average bytes/s since period start × seconds in period / monthly limit |
| Network | Higher of channel utilization and traffic forecast |
| Disk | 100 × (PostgreSQL bytes + ClickHouse bytes) / sum of database limits |

Each minute, take the ten-minute average of each resource. Exclude calibration traffic and measurements from usage calculations and charges.

```text
U = max(avg10(CPU), avg10(RAM), avg10(Network), avg10(Disk))
X = min(1, max(0, (U − 70) / 20))
k = 32 ^ (X²)
K = mean of the minute values of k over the hour
```

The multiplier is 1× up to 70%, 2.38× at 80% and 32× from 90% onward. The hourly rates are M × K and D × K. Load affects only price. The target reserve for user actions is 10%. An hour without valid samples is free.

### 4. Hourly charges

- **N** counts the user's inputs and outputs for the hour. The Output owner pays for the outgoing message, the Input owner for the incoming one. Increment exactly one counter at each end. Cross-instance Links count twice, local traffic and publications without Links count once. Delivery retries and message size do not affect the price.
- **B** sums `stored_bytes` across the user's UnitIOs in both databases at hour close, even without messages. Data imported before the snapshot counts in full. Removed data is excluded. Export and deletion are free even at zero balance. There are no per-user storage quotas.

```text
N = Σ(local_in + local_out + 2 × (external_in + external_out))
Charge = round_to_wei(K × (M × N / 3,600 + D × B / 10⁹))
```

Round the hourly total only, to the nearest wei with exact halves rounded down. With billing off, there are no charges or balance-based suspensions.

| User setting | Rule |
|---|---|
| `is_billing_bonus_only` | “Bonus only” is on by default. Turning it off allows spending from the main balance after the bonus, within the same cap |
| `billing_daily_limit_wei` | L caps combined deductions from both balances per UTC day. It starts at F. Only the user can change L afterward. A zero cap prevents all deductions |
| Changes to terms | If M or D increases or F decreases, we propose asking for renewed consent before charging the main balance again |

```text
Spent today = Σ(bonus_debit_wei + main_debit_wei)
Remaining cap = max(0, L − spent today)
Capped charge = min(hourly charge, remaining cap)
Bonus debit = min(capped charge, remaining bonus)
Main debit = 0 if is_billing_bonus_only, otherwise min(capped charge − bonus debit, main balance)
```

Only actual deductions for the current UTC day count toward the cap. Deposits and changes to “Bonus only” do not reset spending. Suspend processing, forwarding and storing UnitIO messages when the cap or available funds run out. No debt accrues. At 00:00 UTC, close the previous day's final hour before resetting daily spending and topping up the bonus to F.

### 5. Client calculator

Show **Current** and **Proposed** side by side as the Owner edits values, before saving. The client previews locally. The server applies the same formulas at hour close.

| Metric | What the Owner sees |
|---|---|
| Load | Utilization of each resource as a percentage |
| K | Load multiplier and the resource driving it |
| M | Price per 3,600 local messages before and after applying K |
| D | Price per GB at hour close before and after applying K |
| `local_in` | Local incoming messages per hour |
| `local_out` | Local outgoing messages per hour |
| `external_in` | External incoming messages per hour |
| `external_out` | External outgoing messages per hour |
| N | Weighted hourly message count across all directions |
| B | Data at hour close. Enter MB for the scenario |
| Message cost | K × M × N / 3,600 |
| Storage cost | K × D × B / 10⁹, with B in bytes |
| Hourly cost | Sum of both components rounded to wei |
| Daily cost | Cost over 24 hours at the same load |
| Bonus coverage | At constant K the bonus covers a fraction F / (100 × P × K) of Q or V. Show messages per second, MB and combinations |
| Excess over bonus | Daily cost above F before personal caps |
| Users covered by the bonus | Users whose costs F would cover when replaying the last full UTC day hour by hour |
| Total excess over bonuses | Change in total excess over F across users for the same day before personal caps |

**Example.** P = 2,400 Gwei, F = 240 Gwei, Q = 1,000 operations/s, V = 100 GB. M is 10 Gwei and D is 100 Gwei. At K = 1 the bonus covers one local message per second or 100 MB. With 1,800 local messages per hour and 50 MB stored, daily usage costs 240 Gwei.

At K = 2 the projected cost is 480 Gwei. If the user sets L to 300 Gwei and allows main balance spending, deduct 240 Gwei from the bonus and up to 60 Gwei from the main balance. In “Bonus only” mode, deduct only 240 Gwei.

The federation directory shows the last complete hour’s rates or “Free”. No peer data enters the calculation.

[Table changes, complete field lists and types](/roadmap/monetisation-tables)

## User balance

1. Free tokens are credited daily in an amount set by the Instance Owner
    - A top-up cannot raise the free token balance above the target amount, so free tokens do not accumulate
1. Paid tokens are topped up using crypto; free tokens are spent first, and paid tokens are spent last

## Instance Owner

1. Sets hardware limits:
    - Network bandwidth
    - The machine's monthly traffic limit
1. Sets the daily free token allowance for the entire instance
1. Can grant tokens at their discretion
1. Sets the instance wallet address
1. Sets the instance's base price
    - For example, $200 means that at N% utilization, the Owner expects to receive 200 USDT
    - There will be no other pricing parameters, to avoid overloading the Owner with settings
1. Schedules downtime with alerts for users
1. Can increase the number of Ethereum nodes

## Load moderation

An `Admin` will be able to stop individual Units that overload federation. If a Repo is used to create such Units, an `Admin` will be able to disable that Repo and stop all Units linked to it.

## Data storage

- Define a standard rate for data storage, since imports and exports can involve very large amounts of data.

## MessageProcessor changes

- When a user runs out of tokens, message forwarding for their Unit is suspended

## Wishlist

- A publicly available monetization dashboard on every instance showing how much money came in and how much was spent over a specified period
- A repo hosting cost metric so users can estimate the cost of hosting a particular repo
- Expose monetization parameters in /instences/current
- Rate forecasts for an hour, a week and a month
