# Moving from schema_example.json

Move custom topic names to the `input` and `output` sections of [`unit.yml`](/developer/files/struct-unit-yml). Declare each topic's type and constraints. The server supplies standard topics from the `v1` dictionary.

Use addresses from [`io_topics.yml`](/developer/files/struct-io-topics-yml) in the program. Configure the pipeline for the relevant UnitIO to process it with DataPipe in 1.6. [Migrating a Unit from 1.5](/developer/migration-1-6).
