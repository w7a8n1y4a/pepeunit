# Key-based sign-in

Users sign in with an `ML-DSA-87` key pair (FIPS 204). The client stores the private key, and the server stores the public key and its hash.

## Registration

1. Open `Registration` → `Generate key`. The client creates the key pair locally.
2. Use `Download key` to back up your private key.
3. At the first sign-in to a [selected instance](/user/network#favorite-instance), the client registers the public key with `POST /users`. The `public_key` field contains Base64. The decoded `ML-DSA-87` key is 2592 bytes.
4. The server computes the SHA-256 fingerprint of the public key and creates an account with `Active` status and the `User` role.

## Sign-in

Load your saved key through `Login` → `Load key`. Signing in to an instance with a registered key takes two requests without a token.

1. Send `POST /auth/challenge` with the hexadecimal SHA-256 of the public key in `hash_public_key`. The server issues an HS256-signed `challenge` with the domain, user UUID, hash, and `jti`, valid for 120 seconds. Redis stores the one-time `jti`.
2. The client signs the received `challenge` bytes with the `ML-DSA-87` key and an empty context. `POST /auth/token` accepts the `challenge` and Base64 `signature`. The server verifies the signature and domain, atomically consumes the `jti`, and returns a token.

### User session

- Send the token in `x-auth-token` only to the instance that issued it.
- Once the client receives the token, it requests [instance details](/development-pepeunit/mechanics/api#requests).
- `pu_instance_user_auth_token_expiration` sets the user JWT lifetime.
- Session validation checks the current role and account status.

## Tokens of other agents

| Agent | Scope and lifetime |
| --- | --- |
| `Unit` | Unit UUID, non-expiring `PU_AUTH_TOKEN` from the environment |
| `Backend` | Internal token tied to the instance domain |

## Telegram

1. Enable the bot in instance settings (`pu_ff_telegram_bot_enable`).
2. Request a link with `POST /auth/telegram-link`. Its one-time code expires in 60 seconds.
3. Open the link. The bot associates the `chat_id` with the account and checks it on subsequent commands.

## Where to look at the code

In `pepeunit_server`, enrollment and sign-in live in `src/use_cases/identity`. Tokens are in `src/interface_adapters/outbound/security/jwt.rs`. The [server CLI](/deployment/docker/deploy#registration-and-owner) assigns the instance owner.

## Troubleshooting sign-in

| Symptom | Action |
| --- | --- |
| A key is loaded, but no server profile appears | Choose a favorite instance. A single public key can have different UUIDs and roles on different servers |
| The server rejected a used or expired `challenge` | Request another challenge and sign the exact string returned. Resending an old signature cannot extend the lifetime |
| A token was issued, but details are unavailable | Check the domain, session lifetime, account status, and [resource permissions](/development-pepeunit/mechanics/permission) |
| You need your existing profile on another device | Load your saved account private key, then select the same instance. To copy data to another account, use [account transfer](/user/account) |

The server uses `identity.pem` to identify itself in the [federation](/development-pepeunit/mechanics/federation). Users sign in with their own private keys.
