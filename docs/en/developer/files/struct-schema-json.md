# Moving from schema.json

A device on Pepeunit 1.5 read `schema.json`. Use [`io_topics.yml`](/developer/files/struct-io-topics-yml) for 1.6. The server builds the map from the selected [manifest](/developer/files/struct-unit-yml) and serves it separately from firmware.

Update the map reader, the subscriptions, and the `IOTopicsUpdate` handler. [Migrating a Unit from 1.5](/developer/migration-1-6).
