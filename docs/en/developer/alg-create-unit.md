# Building a Unit

This guide uses a program that publishes temperature and accepts a command to enable sampling. Start it on a computer first, then move it to the target device.

## Define the contract

1. Create a Git repository and place [`unit.yml`](/developer/files/struct-unit-yml) at its root.
2. Describe the purpose, execution type, and platforms in `search`. Declare user settings in `env`. Use `input` and `output` to specify types, constraints, codecs, and QoS.
3. Check the manifest with `Library` → `Tools` → `Validate manifest`. Generate the [README](/developer/files/struct-readme) and explain how to start the program on the device.

## Connect the program

1. Choose a [library](/developer/libraries/framework) that supports the 1.6 contract or implement the same HTTP and MQTT exchange.
2. Read [`.env`](/developer/files/struct-env-json), fetch [`io_topics.yml`](/developer/files/struct-io-topics-yml), and connect to MQTT with the Unit token.
3. Subscribe to `set_sampling` and publish a number to `temperature`. If you manage subscriptions manually, use `topic` and `qos` from the map. Check the [message formats](/developer/mqtt/struct-topic-messages).
4. Add [state and logs](/developer/mqtt/state-mqtt-send) and [command](/developer/mqtt/default-mqtt-command) handlers. Report the SHA actually installed after an update.

## Test on an instance

1. [Add the repository](/user/repo), synchronize it, and [create a Unit](/user/unit/create-unit) with the intended branch.
2. Fill in the environment and [start the Unit](/user/unit/create-physic-unit). For a compiled Unit, attach the [build to a release](/developer/release-assets) first.
3. Check that the state appears. Send `true` to the input and confirm that the output publishes values. Link it to a compatible input and check delivery.
4. To test updates, add a commit, synchronize the repository, and select the new version. Check that the installed commit in the device state changes after installation.
