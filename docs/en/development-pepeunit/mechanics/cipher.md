# Encryption

The server encrypts private Repo credentials, saved Unit environment values, and Unit Storage with `PU_ENCRYPT_KEY`. The Compose generator creates 32 random bytes for AES-256-GCM. The server also accepts 16- or 24-byte keys for AES-128-GCM and AES-192-GCM. [Backend environment](/deployment/env-variables/backend#secret-keys).

## Format

The envelope uses `base64(nonce).base64(ciphertext_and_tag)`. Each encryption generates a random 12-byte nonce and appends a 16-byte tag to the ciphertext. The server implements this in `src/interface_adapters/outbound/security/text_cipher.rs`.

Keep the key with the backup so the server can read encrypted data after restoration. `pu_instance_cipher_max_length` in [instance settings](/deployment/instance-settings) bounds the Unit environment and state storage.

## Application messages

The SDKs provide AES-GCM for application data and use the same format. The device environment's `PU_ENCRYPT_KEY` belongs to that Unit. Declare an IO type that matches the actual transmitted value. REST and MQTT TLS are configured at deployment.
