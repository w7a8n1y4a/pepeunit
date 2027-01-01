part of 'pepeunit_api.dart';

BigInt _integer(Object? value) => BigInt.parse('$value', radix: 10);

DateTime _utc(Object? value) => DateTime.parse(value as String).toUtc();

BillingAccount _account(Map<String, Object?> row) => BillingAccount(
  enabled: row['is_billing_enabled'] as bool,
  address: row['eth_address'] as String?,
  boundAt: row['eth_bound_at'] == null ? null : _utc(row['eth_bound_at']),
  instanceAddress: row['instance_eth_address'] as String?,
  bonus: _integer(row['bonus_balance_wei']),
  main: _integer(row['main_balance_wei']),
  bonusOnly: row['is_billing_bonus_only'] as bool,
  limit: _integer(row['billing_daily_limit_wei']),
  spent: _integer(row['spent_today_wei']),
  dailyBonus: _integer(row['daily_bonus_wei']),
  baseMessagePrice: PublishedRate.parse(row['base_message_price_wei']),
  baseStoragePrice: PublishedRate.parse(row['base_storage_price_wei']),
);

mixin _BillingApi on _ApiTransport {
  Future<BillingAccount> billingAccount(String token) async =>
      _account(await _getObject(token, '/billing'));

  Future<BillingAccount> updateBilling(
    String token, {
    required bool bonusOnly,
    required BigInt limit,
  }) async => _account(
    _object(
      await _send(
        'PATCH',
        '/billing',
        token: token,
        body: {
          'is_billing_bonus_only': bonusOnly,
          'billing_daily_limit_wei': '$limit',
        },
      ),
    ),
  );

  Future<WalletChallenge> walletChallenge(String token, String address) async {
    final row = _object(
      await _send(
        'POST',
        '/billing/wallet/challenge',
        token: token,
        body: {'eth_address': address},
      ),
    );
    return WalletChallenge(row['message'] as String, _utc(row['expires_at']));
  }

  Future<WalletBinding> bindWallet(
    String token,
    String address,
    String signature,
  ) async {
    final row = _object(
      await _send(
        'POST',
        '/billing/wallet/bind',
        token: token,
        body: {'eth_address': address, 'signature': signature},
      ),
    );
    return (
      address: row['eth_address'] as String,
      boundAt: _utc(row['eth_bound_at']),
    );
  }

  Future<List<BillingDebit>> billingDebits(
    String token,
    int offset,
    int limit,
  ) async => _list(
    await _send(
      'GET',
      '/billing/hours',
      token: token,
      query: {'offset': offset, 'limit': limit},
    ),
    _readDebit,
  );

  Future<List<BillingDeposit>> billingDeposits(
    String token,
    int offset,
    int limit,
  ) async => _list(
    await _send(
      'GET',
      '/billing/deposits',
      token: token,
      query: {'offset': offset, 'limit': limit},
    ),
    _readDeposit,
  );

  Future<TransactionPage> billingHistory(
    String token,
    TransactionQuery query,
  ) async {
    final page = _object(
      await _send(
        'GET',
        '/billing/history',
        token: token,
        query: {
          'kind': query.kind.name,
          'instance': query.instance,
          'sort': query.order.sort,
          'order': query.order.direction,
          if (query.search.trim().isNotEmpty)
            'search_string': query.search.trim(),
          'group_by': query.groupBy.name,
          'group': query.group,
          'offset': query.offset,
          'limit': query.limit,
        },
      ),
    );
    final rows = <BillingOperation>[];
    for (final item in page['items'] as List) {
      final row = (item as Map).cast<String, Object?>();
      final group = row['group_key'] as String?;
      final amount = _integer(row['amount_wei']);
      if (query.kind == TransactionKind.hours && amount == BigInt.zero) {
        continue;
      }
      rows.add(
        BillingOperation(
          time: _utc(row['occurred_at']),
          amount: amount,
          group: group,
          count: row['operation_count'] as int? ?? 1,
          user: row['user_uuid'] as String?,
          login: row['login'] as String?,
          keyHash: row['hash_public_key'] as String?,
          deposit: group == null && query.kind == TransactionKind.deposits
              ? _readDeposit(row)
              : null,
          debit: group == null && query.kind == TransactionKind.hours
              ? _readDebit(row)
              : null,
        ),
      );
    }
    return (count: page['total_count'] as int, rows: rows);
  }

  Future<void> grantBonus(String token, String userUuid, BigInt amount) async {
    await _send(
      'POST',
      '/billing/bonus',
      token: token,
      body: {'user_uuid': userUuid, 'amount_wei': '$amount'},
    );
  }

  Future<void> broadcastNotice(String token, String message) async {
    await _send(
      'POST',
      '/billing/broadcast',
      token: token,
      body: {'message': message},
    );
  }

  Future<CalibrationReport> calibrationReport(String token) async {
    final data = await _getObject(token, '/billing/calibration');
    DateTime? date(Object? value) => value == null ? null : _utc(value);
    return (
      running: data['is_calibrating'] as bool,
      ops: data['calibrated_ops_per_second'] as int?,
      calibratedAt: date(data['calibrated_at']),
      runs: [
        for (final row in (data['runs'] as List).cast<Map>())
          (
            id: row['operation_uuid'] as String,
            started: _utc(row['started_at']),
            finished: date(row['finished_at']),
            status: row['status'] as String,
            ops: row['ops_per_second'] as int?,
            reason: row['stop_reason'] as String?,
            resourceLimit: (row['resource_limit_percent'] as num).toDouble(),
            networkLimit: row['network_limit_bytes_per_second'] as int?,
            seconds: row['step_seconds'] as int,
            routeCount: row['route_count'] as int? ?? 1,
            mqttQueueLimit: row['mqtt_queue_limit'] as int?,
            mqttWindow: row['mqtt_window'] as int?,
            mqttRateLimit: row['mqtt_rate_limit'] as int?,
            steps: [
              for (final step in (row['steps'] as List).cast<Map>())
                (
                  rate: step['messages_per_second'] as int,
                  expected: step['expected_messages'] as int,
                  processed: step['processed_messages'] as int,
                  delivered: step['delivered_messages'] as int,
                  stored: step['stored_messages'] as int,
                  durationMs: step['duration_ms'] as int,
                  mqttWindow: step['mqtt_window'] as int?,
                  mqttSent: step['mqtt_sent_messages'] as int?,
                  mqttReceived: step['mqtt_received_messages'] as int?,
                  mqttQueueFullDrops: step['mqtt_queue_full_drops'] as int?,
                  mqttQuotaDrops: step['mqtt_quota_drops'] as int?,
                  mqttElapsedMs: step['mqtt_elapsed_ms'] as int?,
                  mqttBrokerSentPerSecond:
                      (step['mqtt_broker_sent_per_second'] as num?)?.toDouble(),
                  routingSamples: step['routing_samples'] as int?,
                  queueP95UpperMicros: step['queue_p95_upper_micros'] as int?,
                  publishP95UpperMicros:
                      step['publish_p95_upper_micros'] as int?,
                  mqttMaxLagMs: step['mqtt_max_lag_ms'] as int?,
                  dataPipeWaitMs: step['datapipe_wait_ms'] as int?,
                  cpu: (step['cpu_percent'] as num?)?.toDouble(),
                  ram: (step['ram_percent'] as num?)?.toDouble(),
                  network: (step['network_percent'] as num?)?.toDouble(),
                  speed: (step['network_bytes_per_second'] as num?)?.toDouble(),
                  reason: step['stop_reason'] as String?,
                ),
            ],
          ),
      ],
    );
  }

  Future<void> startCalibration(String token) async {
    await _send('POST', '/billing/calibration', token: token);
  }

  Future<BillingPreview> billingPreview(String token) async {
    final data = await _getObject(token, '/billing/preview');
    return BillingPreview(
      isCalibrating: data['is_calibrating'] == true,
      samples: [
        for (final sample in (data['samples'] as List).cast<Map>())
          if (sample['is_calibration'] != true && sample['is_calibration'] != 1)
            BillingSample(
              cpu: (sample['cpu_percent'] as num).toDouble(),
              ram: (sample['ram_percent'] as num).toDouble(),
              speed:
                  (sample['network_rx_bytes_per_second'] as num).toDouble() +
                  (sample['network_tx_bytes_per_second'] as num).toDouble(),
              forecast: (sample['forecast_bytes'] as num).toDouble(),
              disk:
                  (sample['pg_used_bytes'] as num).toDouble() +
                  (sample['cc_used_bytes'] as num).toDouble(),
            ),
      ],
      hours: [
        for (final hour in (data['hours'] as List).cast<Map>())
          BillingHour(
            hour['user_uuid'] as String,
            BillingUsage(
              _integer(hour['weighted_messages']),
              _integer(hour['stored_bytes']),
            ),
            scaledMultiplier((hour['multiplier'] as num?)?.toDouble() ?? 0),
          ),
      ],
    );
  }
}

BillingDebit _readDebit(Map<String, Object?> row) => BillingDebit(
  hour: _utc(row['occurred_at'] ?? row['hour_utc']),
  messages: _integer(row['weighted_messages']),
  bytes: _integer(row['stored_bytes']),
  calculated: _integer(row['calculated_wei']),
  limit: _integer(row['effective_daily_limit_wei']),
  bonus: _integer(row['bonus_debit_wei']),
  main: _integer(row['main_debit_wei']),
);

BillingDeposit _readDeposit(Map<String, Object?> row) => BillingDeposit(
  confirmed: _utc(row['occurred_at'] ?? row['confirmed_at']),
  hash: row['tx_hash'] as String,
  chain: '${row['chain_id']}',
  block: '${row['block_number']}',
  blockHash: row['block_hash'] as String,
  sender: row['from_address'] as String,
  recipient: row['to_address'] as String,
  amount: _integer(row['amount_wei']),
);
