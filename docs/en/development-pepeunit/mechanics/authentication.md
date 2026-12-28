# Key-based sign-in

Users sign in with an `ML-DSA-87` key pair (FIPS 204). The client stores the private key, and the server stores the public key and its hash.

## Registration

`Registration` → `Generate key` creates the key pair locally. The first time you sign in to a [selected instance](/user/network#favorite-instance), the client registers your public key there. `POST /users` accepts a Base64 `public_key`. The decoded `ML-DSA-87` key is 2592 bytes. The server computes SHA-256 and creates an account with `Active` status and the `User` role. Keep a backup of the private key saved through `Download key`.

## Sign-in

Load your saved key through `Login` → `Load key`. Signing in to an instance with a registered key takes two requests without a token.

1. Send `POST /auth/challenge` with the hexadecimal SHA-256 of the public key in `hash_public_key`. The server issues an HS256-signed `challenge` with the domain, user UUID, hash, and `jti`, valid for 120 seconds. Redis stores the one-time `jti`.
2. The client signs the received `challenge` bytes with the `ML-DSA-87` key and an empty context. `POST /auth/token` accepts the `challenge` and Base64 `signature`. The server verifies the signature and domain, atomically consumes the `jti`, and returns a token.

Send the token in `x-auth-token` only to the instance that issued it. Once the client receives the token, it requests [instance details](/development-pepeunit/mechanics/api#requests). `pu_instance_user_auth_token_expiration` sets the user JWT lifetime. Session validation checks the current role and account status.

## Tokens of other agents

| Agent | Scope and lifetime |
| --- | --- |
| `Unit` | Unit UUID, non-expiring `PU_AUTH_TOKEN` from the environment |
| `Backend` | Internal token tied to the instance domain |

## Telegram

`POST /auth/telegram-link` returns a bot link with a one-time code valid for 60 seconds. The bot associates `chat_id` with the account and checks it on subsequent commands. Enable `pu_ff_telegram_bot_enable` for account linking.

## Where to look at the code

In `pepeunit_server`, enrollment and sign-in live in `src/use_cases/identity`. Tokens are in `src/interface_adapters/outbound/security/jwt.rs`. The [server CLI](/deployment/docker/deploy#registration-and-owner) assigns the instance owner.
