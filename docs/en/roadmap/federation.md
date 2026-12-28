# Instance federation

In 1.7.0, gRPC will replace [REST polling between instances](/development-pepeunit/mechanics/federation). Internal links and `unit.yml` will stay intact. Restoring an instance from backup requires its original private key.

## Account migration

### Export

The server returns an encrypted archive without keeping a copy. Each export key appears in plain text in the result row of the private export notification. Users who link Telegram and enable notification copies also receive the key from the bot.

**Archive contents**

- Profile, settings, and dashboards without the source account ID, public key, or fingerprint.
- Units, their state, environment, Unit Storage, `PU_SECRET_KEY`, and `PU_ENCRYPT_KEY`.
- UnitIO, their settings, last saved values, and internal links with both endpoints in the archive.
- Repository URLs, tag names, selected release asset names, and private repository credentials.

The archive excludes DataPipe settings and data, logs, and other ClickHouse data. [Export UnitIO history separately](/user/datapipe/import).

### Import

The user uploads the archive and key to the destination account. The instance looks up tags by name, validates the current `unit.yml`, and checks that the selected release assets are available. If a developer moved a tag to another commit, the import uses the tag’s current contents. A failed import leaves data unchanged. The user receives a notification with the result.

New objects receive new UUIDs. The instance restores references, re-encrypts secrets, preserves Unit keys, and issues a new `PU_AUTH_TOKEN` for each Unit.

The size limit is 10 MiB both before and after unpacking. Exports and imports share a limit of one active operation per account and ten per instance.

### Switching a running Unit

1. The `Creator` downloads the [complete `.env`](/development-pepeunit/mechanics/alg-env) from the destination and uploads it to the source for one-time delivery. The owner can cancel delivery until the Unit fetches the file.
2. The `Creator` sends `EnvUpdate` over MQTT. To repeat delivery, upload the file again and resend the command.
3. The first state report on the destination confirms the switch.

Unit owners recreate external links and manually remove the old links on the source instance.

## Client and permissions

- **Federation** replaces **Network**. Internal and external links share one form with an instance selector for each endpoint.
- Only registration and sign-in are available without a token.
- Units and UnitIO lose visibility levels and individual permissions. Only the `Creator` can see values, schemas, MQTT topics, full state, firmware version, environment, storage, and DataPipe or change Unit settings.
- An `Owner` or `Admin` can disable Unit creation from a specific repository on their instance.
- The `Owner` can change the instance image, the `Creator` the Unit image, and each user their profile image. Repository images come from the repository URL.
