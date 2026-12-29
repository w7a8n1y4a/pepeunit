# Go

The [Go SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client) module requires Go 1.21 or later.

## Running the example

1. Save the [test Unit's](/developer/libraries/framework) `.env` at the SDK repository root.
2. Run `go run ./example`.
3. In [example/main.go](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client/-/blob/master/example/main.go) check reception on `input_counter`, the increasing `output_counter` and shutdown on Ctrl+C.

## Adding the module

1. Run `go get github.com/w7a8n1y4a/pepeunit_go_client` in your project.
2. Import the module as `pepeunit` alongside the `context` and `log` packages.
3. Use this snippet to publish once in a function taking `ctx context.Context` and returning `error`.

```go
unit, err := pepeunit.NewPepeunitClient(pepeunit.PepeunitClientConfig{
    EnvFilePath: ".env", EnableREST: true, EnableMQTT: true,
})
if err != nil {
    return err
}
unit.SetErrorHandler(func(err error) { log.Print(err) })
unit.SetMQTTInputHandler(func(msg pepeunit.MQTTMessage) {
    if msg.Name == "input_counter" {
        log.Printf("Received %d bytes", len(msg.Payload))
    }
})
if err := unit.Connect(ctx); err != nil {
    return err
}
defer unit.Disconnect(context.Background())
return unit.PublishToTopics(ctx, "output_counter", 42)
```

## Running a service

Run `unit.RunMainCycle(ctx, handler)` after `Connect`, as in the SDK example. Keep the context alive until shutdown. The cycle sends state reports and calls your handler.

- Read the current interval with `unit.GetSettings().GetInt("DELAY_PUB_MSG")`. Subscribe to changes with `SetEnvironmentHandler`.
- Strings and byte slices are sent as supplied. The SDK encodes other values as JSON.

### Transport and updates

- When REST is disabled, provision `io_topics.yml` beside `.env` or set `IOTopicsFilePath`.
- MQTT uses TLS automatically on port 8883. Set `MQTTOptions.TLSConfig` to use TLS on another port.
- Use `InstallUpdate` to customize [release asset](/developer/release-assets) installation.
- Set a `Restart` callback to integrate with a supervisor.
