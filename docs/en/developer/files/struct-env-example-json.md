# Moving from env_example.json

Declare custom settings in the `env` section of [`unit.yml`](/developer/files/struct-unit-yml). Specify types, constraints, and `default` where a common initial value is appropriate. Enter actual passwords in the settings of the individual Unit.

The server validates values from the JSON editor and builds the device [`.env`](/developer/files/struct-env-json). [Migrating a Unit from 1.5](/developer/migration-1-6).
