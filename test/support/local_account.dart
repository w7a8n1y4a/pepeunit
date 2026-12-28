import 'package:pepeunit_client/account/vault.dart';

/// A local account for tests that use existing sessions and never sign requests.
void useLocalAccount(Vault vault) {
  vault
    ..publicKey = 'dGVzdA=='
    ..secretKey = 'dGVzdA==';
}
