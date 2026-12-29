# Encryption

The server encrypts private Repo credentials, saved Unit environment values, and Unit Storage with `PU_ENCRYPT_KEY`.

| Key length | Algorithm | Usage |
| --- | --- | --- |
| 32 bytes | AES-256-GCM | Compose generates a random key of this size |
| 24 bytes | AES-192-GCM | Accepted by the server |
| 16 bytes | AES-128-GCM | Accepted by the server |

[Backend environment](/deployment/env-variables/backend#secret-keys).

## Format

The envelope uses `base64(nonce).base64(ciphertext_and_tag)`.

- Each encryption generates a random 12-byte nonce and appends a 16-byte tag to the ciphertext.
- The server implements this in `src/interface_adapters/outbound/security/text_cipher.rs`.

Keep the key with the backup so the server can read encrypted data after restoration. `pu_instance_cipher_max_length` in [instance settings](/deployment/instance-settings) bounds the Unit environment and state storage.

## Application messages

The SDKs provide AES-GCM for application data and use the same format.

- The device environment's `PU_ENCRYPT_KEY` belongs to that Unit.
- Declare an IO type that matches the actual transmitted value.
- REST and MQTT TLS are configured at deployment.

## Which key to keep for recovery

| Object | Keep | Used for |
| --- | --- | --- |
| Instance | Original `PU_SECRET_KEY` and `PU_ENCRYPT_KEY` from the settings | Server tokens and previously encrypted data |
| Federation | Deployment `identity.pem` | Proving the server identity to peers |
| User | Downloaded account private key | Signing a login challenge or a link proposal |
| Unit | Its own configuration and keys | Running device software and exchanging application data |
| Account transfer | The `.tar.gz.cms` file and the key from the notification for that export | Decrypting that particular archive during import |

- Use an [instance backup](/deployment/docker/backup-update) to recover the whole installation.
- Use an [account archive](/user/account) to transfer a user's data.
- Store the export key separately from the file.
- Keep keys and complete Unit environments out of diagnostic messages.
