import 'amounts.dart';

class BillingAccount {
  const BillingAccount({
    required this.enabled,
    required this.address,
    required this.boundAt,
    required this.instanceAddress,
    required this.bonus,
    required this.main,
    required this.bonusOnly,
    required this.limit,
    required this.spent,
    required this.dailyBonus,
    this.baseMessagePrice,
    this.baseStoragePrice,
  });

  final bool enabled;
  final String? address;
  final DateTime? boundAt;
  final String? instanceAddress;
  final BigInt bonus;
  final BigInt main;
  final bool bonusOnly;
  final BigInt limit;
  final BigInt spent;
  final BigInt dailyBonus;
  final PublishedRate? baseMessagePrice;
  final PublishedRate? baseStoragePrice;

  BigInt get remaining => positivePart(limit - spent);
  BigInt get available {
    final funds = positivePart(bonus) + (bonusOnly ? BigInt.zero : main);
    return funds < remaining ? funds : remaining;
  }

  bool get paused => enabled && available == BigInt.zero;

  BillingAccount withWallet(WalletBinding wallet) => BillingAccount(
    enabled: enabled,
    address: wallet.address,
    boundAt: wallet.boundAt,
    instanceAddress: instanceAddress,
    bonus: bonus,
    main: main,
    bonusOnly: bonusOnly,
    limit: limit,
    spent: spent,
    dailyBonus: dailyBonus,
    baseMessagePrice: baseMessagePrice,
    baseStoragePrice: baseStoragePrice,
  );
}

typedef WalletBinding = ({String address, DateTime boundAt});

class WalletChallenge {
  const WalletChallenge(this.message, this.expiresAt);
  final String message;
  final DateTime expiresAt;

  bool matches({
    required String domain,
    required String user,
    required String hash,
    required String address,
    String? previous,
  }) {
    final lines = message.split('\n');
    final matchesAction = previous == null
        ? lines.first ==
                  'Pepeunit: link my Ethereum wallet to this account for deposits.' ||
              lines.first == 'Pepeunit: permanently link my Ethereum wallet to this account for deposits.'
        : lines.first ==
              'Pepeunit: replace my Ethereum deposit wallet ${previous.toLowerCase()} for this account.';
    return lines.length == 8 &&
        matchesAction &&
        lines[1].toLowerCase() == 'instance: ${domain.toLowerCase()}' &&
        lines[2] == 'Account: $user' &&
        lines[3] == 'Account key hash: $hash' &&
        lines[4] == 'Wallet: ${address.toLowerCase()}' &&
        lines[5] == 'Chain ID: 1' &&
        RegExp(r'^Nonce: [0-9a-f]{32}$').hasMatch(lines[6]) &&
        lines[7].startsWith('Expires: ') &&
        DateTime.tryParse(lines[7].substring(9))?.toUtc() == expiresAt;
  }
}

class BillingDebit {
  const BillingDebit({
    required this.hour,
    required this.messages,
    required this.bytes,
    required this.calculated,
    required this.limit,
    required this.bonus,
    required this.main,
  });
  final DateTime hour;
  final BigInt messages;
  final BigInt bytes;
  final BigInt calculated;
  final BigInt limit;
  final BigInt bonus;
  final BigInt main;
}

class BillingDeposit {
  const BillingDeposit({
    required this.confirmed,
    required this.hash,
    required this.chain,
    required this.block,
    required this.blockHash,
    required this.sender,
    required this.recipient,
    required this.amount,
  });
  final DateTime confirmed;
  final String hash;
  final String chain;
  final String block;
  final String blockHash;
  final String sender;
  final String recipient;
  final BigInt amount;
}
