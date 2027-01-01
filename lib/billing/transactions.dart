import '../account/key_mark.dart';
import 'account.dart';

enum TransactionKind { hours, deposits, bonuses }

enum TransactionGroup { none, day, user, wallet }

enum TransactionOrder {
  recent('time', 'desc'),
  oldest('time', 'asc'),
  largest('amount', 'desc'),
  smallest('amount', 'asc');

  const TransactionOrder(this.sort, this.direction);
  final String sort;
  final String direction;
}

class TransactionQuery {
  const TransactionQuery({
    required this.kind,
    required this.instance,
    required this.limit,
    this.offset = 0,
    this.order = TransactionOrder.recent,
    this.search = '',
    this.groupBy = TransactionGroup.none,
    this.group,
  });
  final TransactionKind kind;
  final bool instance;
  final TransactionOrder order;
  final String search;
  final TransactionGroup groupBy;
  final String? group;
  final int offset;
  final int limit;
}

typedef TransactionPage = ({int count, List<BillingOperation> rows});

class BillingOperation {
  const BillingOperation({
    required this.time,
    required this.amount,
    required this.count,
    this.group,
    this.user,
    this.login,
    this.keyHash,
    this.debit,
    this.deposit,
  });

  final DateTime time;
  final BigInt amount;
  final int count;
  final String? group;
  final String? user;
  final String? login;
  final String? keyHash;
  final BillingDebit? debit;
  final BillingDeposit? deposit;

  String? get userLabel {
    if (user == null) return null;
    if (login?.isNotEmpty == true) return login;
    final hash = keyHash;
    return hash != null && hash.length >= 12
        ? shortKeyHash(hash)
        : compactReference(user!);
  }
}

String compactReference(String value) => value.length <= 16
    ? value
    : '${value.substring(0, 8)}…${value.substring(value.length - 6)}';
