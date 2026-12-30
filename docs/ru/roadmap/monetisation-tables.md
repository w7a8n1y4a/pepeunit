# Таблицы монетизации

[Настройки и формула списания](/roadmap/monetisation)

Для существующих таблиц перечислены только добавляемые поля (**+**). Для новых таблиц приведён полный состав. **?** допускает NULL, остальные поля обязательны. Время в UTC, денежные суммы в целых wei, размеры в байтах. 1 ГБ = 10⁹ байт.

| БД | Таблица | Действие |
|---|---|---|
| ClickHouse | `instance_resources_samples` | Изменить |
| ClickHouse | `unit_io_resources_aggregation` | Изменить |
| ClickHouse | `unit_io_storage_hours` | Добавить |
| PostgreSQL | `instance_settings` | Изменить |
| PostgreSQL | `users` | Изменить |
| PostgreSQL | `billing_rate_hours` | Добавить |
| PostgreSQL | `billing_user_hours` | Добавить |
| PostgreSQL | `billing_eth_deposits` | Добавить |

Для `Calibration` используем существующие `operation_tasks` и `notifications` без изменения столбцов. В задаче сохраняем статус и результат прогона, в настройках — последний успешный Q и дату.

## instance_resources_samples

Изменить в ClickHouse. Один замер в минуту. История измерений хранится 90 дней.

| Поле | Тип | Назначение |
|---|---|---|
| **+** `network_rx_bytes_per_second` | Float64 | Средняя скорость приёма за минуту, байт/с |
| **+** `network_tx_bytes_per_second` | Float64 | Средняя скорость передачи за минуту, байт/с |
| **+** `pu_instance_network_monthly_traffic_limit` | UInt64 | Лимит трафика в байтах на момент замера. Расход за месяц считаем по минутным замерам |
| **+** `pu_instance_network_traffic_reset_day` | UInt8 | День начала расчётного месяца на момент замера |
| **+** `pg_used_bytes` | UInt64 | Занято PostgreSQL, байты |
| **+** `cc_used_bytes` | UInt64 | Занято ClickHouse, байты |
| **+** `pu_instance_pg_size_limit` | UInt64 | Лимит PostgreSQL на момент замера, байты |
| **+** `pu_instance_cc_size_limit` | UInt64 | Лимит ClickHouse на момент замера, байты |
| **+** `is_calibration` | UInt8 | 1 для тестового замера. Исключаем его из расчёта k и месячного трафика |

## unit_io_resources_aggregation

Изменить в ClickHouse. Суммируем счётчики по ключу из UnitIO, плательщика и начала часа. История за 90 дней.

| Поле | Тип | Назначение |
|---|---|---|
| **+** `user_uuid` | UUID | Плательщик на момент доставки |
| **+** `local_in` | UInt64 | Локальные входящие сообщения, ×1 |
| **+** `local_out` | UInt64 | Локальные исходящие сообщения, ×1 |
| **+** `external_in` | UInt64 | Внешние входящие сообщения, ×2 |
| **+** `external_out` | UInt64 | Внешние исходящие сообщения, ×2 |

## unit_io_storage_hours

Добавить в ClickHouse. Один снимок на UnitIO и плательщика в конце часа. Храним отдельно, чтобы ClickHouse не складывал снимки при объединении счётчиков.

| Поле | Тип | Назначение |
|---|---|---|
| `start_window_datetime` | DateTime | Начало расчётного часа |
| `unit_io_uuid` | UUID | UnitIO, для которого сделан снимок |
| `user_uuid` | UUID | Плательщик на момент снимка |
| `stored_bytes` | UInt64 | Занято на конец часа в обеих БД, включая часы без сообщений |

## billing_rate_hours

Добавить в PostgreSQL. На начало часа фиксируем исходные значения для расчёта M и D. Историю можно пересчитать без текущих настроек. Ставки до списания не округляем.

| Поле | Тип | Назначение |
|---|---|---|
| `hour_utc` | timestamptz | Ключ — начало часа |
| `resource_price_wei` | numeric | Суточная цена P за 1% ресурса на начало часа |
| `daily_bonus_wei` | numeric | Суточный бонус F на начало часа |
| `calibrated_ops_per_second` | numeric | Действовавшая производительность Q |
| `storage_capacity_bytes` | bigint | Сумма лимитов обеих БД. Для V делим на 10⁹ |
| `minute_multipliers` | numeric[] | 60 позиций по минутам. В пропусках и при калибровке NULL. K — среднее действительных k |

## billing_user_hours

Добавить в PostgreSQL. Одна строка на пользователя за час. Проверку лимита, запись и уменьшение бонуса проводим одной транзакцией. Повторное закрытие часа не списывает деньги дважды. За сутки суммируем `bonus_debit_wei + main_debit_wei` по пользователю и дате `hour_utc` в UTC.

| Поле | Тип | Назначение |
|---|---|---|
| `user_uuid` | uuid | Плательщик. Первая часть составного ключа |
| `hour_utc` | timestamptz | Начало часа. Вторая часть ключа и ссылка на ставку часа |
| `weighted_messages` | bigint | N по всем UnitIO с учётом ×2 |
| `stored_bytes` | bigint | Сумма снимков UnitIO пользователя на конец часа, в байтах |
| `calculated_wei` | numeric | Расчётный расход до применения суточного лимита и проверки остатков |
| `effective_daily_limit_wei` | numeric | Общий суточный лимит L на момент списания. Действует и в режиме «Только бонусы» |
| `bonus_debit_wei` | numeric | Фактически списано с бонусного баланса |
| `main_debit_wei` | numeric | Фактически списано с основного баланса |

## billing_eth_deposits

Добавить в PostgreSQL. Один подтверждённый перевод ETH на кошелёк инстанса. Получателя зачисления фиксируем при учёте перевода.

| Поле | Тип | Назначение |
|---|---|---|
| `chain_id` | bigint | Идентификатор сети. Первая часть уникального ключа перевода |
| `tx_hash` | text | Хеш транзакции. Вторая часть уникального ключа перевода |
| `block_number` | bigint | Номер блока |
| `block_hash` | text | Хеш блока |
| `from_address` | text | Адрес кошелька отправителя |
| `to_address` | text | Адрес кошелька инстанса |
| `amount_wei` | numeric | Сумма перевода в wei |
| `confirmed_at` | timestamptz | Время подтверждения перевода |
| `user_uuid`? | uuid | Кому зачислен платёж. Переводы без привязки не входят в баланс |

## users

Изменить в PostgreSQL. Основной баланс вычисляем как сумму зачислений минус сумму `main_debit_wei`.

| Поле | Тип | Назначение |
|---|---|---|
| **+** `eth_address`? | text | Уникальный адрес Ethereum, подтверждённый подписью |
| **+** `eth_bound_at`? | timestamptz | Время подтверждения владения кошельком |
| **+** `bonus_balance_wei` | numeric | Остаток бонуса в wei |
| **+** `is_billing_bonus_only` | boolean | При true разрешены списания только с бонусного баланса. По умолчанию true |
| **+** `billing_daily_limit_wei` | numeric | Общий предел L ≥ 0 для обоих балансов за сутки UTC. При инициализации равен F. Далее его меняет только пользователь |

## instance_settings

Изменить в PostgreSQL. Калькулятор получает M и D из P, Q и V. Отдельных настроек для M и D нет.

| Поле | Тип | Назначение |
|---|---|---|
| **+** `pu_ff_billing_enable` | boolean | Включает биллинг. По умолчанию выключен |
| **+** `pu_ff_registration_enable` | boolean | Разрешает регистрацию новых аккаунтов. По умолчанию включена |
| **+** `pu_billing_resource_price` | numeric | P за 1% одного ресурса в сутки при K = 1. Для биллинга P > 0 |
| **+** `pu_billing_daily_bonus_credits` | numeric | F ≥ 0. Общий суточный бонус на сообщения и хранение |
| **+** `pu_billing_calibrated_ops_per_second`? | numeric | Производительность Q, операций UnitIO/с. До успешной калибровки NULL. Только чтение |
| **+** `pu_billing_calibrated_at`? | timestamptz | Время последней успешной калибровки. До неё NULL. Только чтение |
| **+** `pu_billing_eth_address`? | text | Адрес кошелька инстанса. Обязателен при включённом биллинге |
| **+** `pu_billing_eth_rpc_urls` | text[] | Список RPC-адресов Ethereum. При включённом биллинге нужна хотя бы одна нода. По умолчанию три |
