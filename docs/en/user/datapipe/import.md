# Import data into DataPipe

**Uploading a CSV replaces the selected IO's entire history.** Back it up even if you are adding a single row.

## Preparing the file

1. On a Unit you own, choose an input or output, open `DataPipe` and check the saved policy.
   With `LastValue` you can view the [latest sample](/user/datapipe/datapipe#processing_policy). The three policies below support history imports.
2. Select `Download ZIP` next to `Data`. On the standalone DataPipe screen, use `Download data`. Keep the original ZIP and extract the CSV for editing.
3. Prepare the complete set of rows in UTF-8. Keep the header shown for your policy.
4. Separate columns with commas and use a decimal point. If a value contains a comma or a double quote, wrap the field in double quotes and double each internal quote as in the `TimeWindow` example.
5. Select `Upload CSV` or `Upload data` and choose the CSV itself. After upload, compare the first and last records with the file.

## Row validation

The server validates the rows before replacing the history.

- Sort rows by ascending `create_datetime`.
- Each date must fit the `active_period` and each `state` must pass the filters.
- Put the final values to be stored in the CSV.
- Use ISO 8601 dates with an explicit time zone, for example `2026-12-04T11:23:44Z`.

### API

- The API accepts CSV in the multipart `data` field at `POST /data-pipes/{uuid}/samples/csv`.
- `GET /data-pipes/{uuid}/samples/csv` returns a ZIP.

Use a `UnitIO` UUID. Paths are relative to `/api/v1`.

## NRecords

The row count must fit `n_records_count`. Consecutive rows must satisfy `max_rate` and `last_unique_check` when these filters are active.

```csv
state,create_datetime
9.95,2026-12-04T08:27:00Z
4.21,2026-12-04T09:27:00Z
```

## TimeWindow

Each timestamp must fall between the import time minus `time_window_size` and the import time.

Replace the example timestamp with a recent one. The `max_rate` and `last_unique_check` filters apply.

```csv
state,create_datetime
"{""level"":""info"",""text"":""Connected""}",2026-12-04T11:23:44Z
```

## Aggregation

The `state` is an already aggregated number.

- Both window boundaries fall on whole minutes.
- The end minus the start equals `time_window_size`. The distance between successive window ends is a multiple of that size.
- The difference between `create_datetime` and the window end must be less than the instance's shortest window, which is 60 seconds in 1.6 and 1.7.

The example uses 60-second windows.

```csv
state,create_datetime,start_window_datetime,end_window_datetime
12.53,2026-12-04T08:28:00Z,2026-12-04T08:27:00Z,2026-12-04T08:28:00Z
14.21,2026-12-04T08:29:00Z,2026-12-04T08:28:00Z,2026-12-04T08:29:00Z
```

## If the server rejects the file

A validation error leaves the previous history intact. Check the number and order of fields against the header, then inspect the rows around the error.

- For `TimeWindow`, calculate the age of the oldest sample at upload time.
- For `Aggregation`, check the length of each window and the gaps between windows.

:::warning
If you exceed the instance's row limit, reduce the entire dataset to fit. Uploading in batches would leave only the last successful batch.
:::
