# Go

Для [Go SDK](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client) нужен Go 1.21 или новее.

## Запуск примера

1. Сохраните `.env` [тестового аппарата](/developer/libraries/framework) в корне репозитория SDK.
2. Выполните `go run ./example`.
3. В [example/main.go](https://git.pepemoss.com/pepe/pepeunit/libs/pepeunit_go_client/-/blob/master/example/main.go) проверьте приём `input_counter`, счётчик `output_counter` и завершение по Ctrl+C.

## Подключение модуля

1. В своём проекте выполните `go get github.com/w7a8n1y4a/pepeunit_go_client`.
2. Импортируйте модуль под именем `pepeunit` вместе с пакетами `context` и `log`.
3. Для разовой отправки добавьте фрагмент в функцию с аргументом `ctx context.Context` и результатом `error`.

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

## Длительная работа

После `Connect` запустите `unit.RunMainCycle(ctx, handler)`, как в примере SDK. Контекст должен жить до остановки программы. Цикл отправляет состояние и вызывает обработчик приложения.

- Читайте текущий интервал через `unit.GetSettings().GetInt("DELAY_PUB_MSG")`. Регистрируйте изменения через `SetEnvironmentHandler`.
- Строки и срезы байтов отправляются как есть, остальные значения кодируются в JSON.

### Транспорт и обновление

- Если REST отключён, заранее положите `io_topics.yml` рядом с `.env` или задайте `IOTopicsFilePath`.
- Для MQTT на порту 8883 TLS включён автоматически. На другом порту задайте `MQTTOptions.TLSConfig`.
- Для собственной установки [файла релиза](/developer/release-assets) задайте `InstallUpdate`.
- Для перезапуска под управлением супервизора используйте обработчик `Restart`.
