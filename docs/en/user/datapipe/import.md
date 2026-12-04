# Import data into DataPipe

Open `UnitIO` → `DataPipe` → `Upload data` and choose a CSV file. A successful import replaces the IO's history for its current policy. To save records first, use `Download data` to create a ZIP containing a CSV. With `LastValue`, you can view the [latest sample](/user/datapipe/datapipe#processing-policy).

The server validates the rows before replacing the history. Sort rows by ascending `create_datetime`. Each date must fit the `active_period` and each `state` must pass the filters. Put the final values to be stored in the CSV. Use ISO 8601 dates with an explicit time zone, for example `2026-12-04T11:23:44Z`.

The API accepts CSV in the multipart `data` field at `POST /unit_ios/set_data_pipe_data_csv?uuid=...`. `GET /unit_ios/get_data_pipe_data_csv/{uuid}` returns a ZIP. Use a `UnitIO` UUID. Paths are relative to `/pepeunit/api/v1`.

## NRecords

The row count must fit `n_records_count`. Consecutive rows must satisfy `max_rate` and `last_unique_check` when these filters are active.

```csv
state,create_datetime
9.95,2026-12-04T08:27:00Z
4.21,2026-12-04T09:27:00Z
```

## TimeWindow

Each timestamp must fall between the import time minus `time_window_size` and the import time. Replace the example timestamp with a recent one. The `max_rate` and `last_unique_check` filters apply.

```csv
state,create_datetime
"{""level"":""info"",""text"":""Connected""}",2026-12-04T11:23:44Z
```

## Aggregation

The `state` is an already aggregated number. Both window boundaries fall on whole minutes. The end minus the start equals `time_window_size`. The distance between successive window ends is a multiple of that size. The difference between `create_datetime` and the window end must be less than the instance's shortest window, which is 60 seconds in 1.6.0. The example uses 60-second windows.

```csv
state,create_datetime,start_window_datetime,end_window_datetime
12.53,2026-12-04T08:28:00Z,2026-12-04T08:27:00Z,2026-12-04T08:28:00Z
14.21,2026-12-04T08:29:00Z,2026-12-04T08:28:00Z,2026-12-04T08:29:00Z
```
