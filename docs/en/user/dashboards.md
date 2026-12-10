# Dashboards

A Pepeunit dashboard shows stored [DataPipe](/user/datapipe/datapipe) values. Open it after signing in. Each tile can show several I/Os. You can use another owner's source if they granted you access to that I/O and you can see the device.

1. Open `Dashboards` → `Add dashboard` and enter a name.
2. To add a chart, find a device, expand it and select an I/O with DataPipe configured. For an object, you can select a field from `unit.yml`. A time series preserves each reading's timestamp. A histogram shows how numbers are distributed, including array elements.
3. Check the preview and choose `Apply`. In edit mode you can also move and resize the tiles. Choose `Done` to save the dashboard.

The time range and auto-refresh in the top bar apply to the entire dashboard. Hold Ctrl or Alt and scroll to zoom, or hold Shift and scroll to pan horizontally. The top bar also lets you fit all charts into the view or open the dashboard in full screen.

A tile uses the type and unit from `unit.yml`. The automatic range follows the readings in the selected period. You can set your own limits and unit in the tile settings. The time axis uses DataPipe timestamps and shows local time with its UTC offset. `Last value only` reads the most recent stored record. The count shows the number of DataPipe records in the selected period.
