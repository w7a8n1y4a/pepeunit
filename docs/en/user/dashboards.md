# Dashboards

A Pepeunit dashboard shows stored [DataPipe](/user/datapipe/datapipe) values. Open it after signing in on an instance with DataPipe enabled. Each tile can show several I/Os. You can use another owner's source if they granted you access to that I/O and you can see the device.

Open a Unit you created and choose `Create dashboard` to generate a separate, editable dashboard from its selected `unit.yml`. It starts with a six-hour range and a 30-second refresh. Standard commands sit next to the latest state, RAM usage and log history. Below them, buttons from named input `examples` come first, followed by the latest values of the Unit's outputs.

1. Open `Dashboards` → `Add dashboard` and enter a name.
2. Choose `Add` → `Chart` and enter the tile name. In `Devices`, find a device by name or use the filter to switch between your devices and other devices. Use the arrows to page through results.
3. Expand a device and select the topics. Within each device, you can search and page through accessible I/Os with DataPipe configured. In `Selected I/O`, choose object fields from `unit.yml` and how to read each source. Use `Settings` to configure display, colors, units and range. Select `DataPipe` next to an I/O you own to open its settings. Go back to continue editing the tile.
4. Choose the chart type above the preview and check the result. Select `Add` for a new tile or `Apply` for an existing one. In edit mode, drag a tile by its body to move it. Drag an edge or corner to resize it. Choose `Done` to save the dashboard.

To change the name, select the pencil on a dashboard card or choose `Dashboard settings` → `Rename` on an open dashboard. Save or cancel any layout edits first. Enter a name of 1 to 120 characters that is unique among your dashboards and choose `Save`. The tiles, settings and dashboard links stay intact.

The time range and refresh interval apply to the entire dashboard. Select Refresh to load the data immediately. The control to its right shows the interval. Hold Ctrl and scroll to zoom, or hold Shift and scroll to pan horizontally. Use the buttons in the lower right to center the charts, zoom, fit the charts into view, or enter fullscreen. To delete a dashboard, open its settings and confirm the deletion.

Dashboard cards in the catalog and search show miniature layouts with illustrative charts and controls. Open a card to view the dashboard's live data.

A tile uses the type and unit from `unit.yml`. The automatic range follows the readings in the selected period. You can set your own limits and unit in the tile settings. The time axis uses DataPipe timestamps and shows local time. `Last value only` reads the most recent stored record. The count shows the number of DataPipe records in the selected period.

In the settings of a numeric chart, select `Convert units` to convert the source unit to a compatible UCUM unit, such as `Pa` to `mm[Hg]` or `K` to `Cel`. Select `Formula` to transform each displayed sample, using `N` for the input value. For example, enter `(N - 1) / (N + 1)` or `sqrt(N) * 10`. Use the X field for an ordinary chart and configure X and Y independently on an XY chart. Undefined results leave gaps. Set manual range limits in displayed units. The browser applies both kinds of transformation to existing DataPipe samples when drawing the chart.

To plot a calculation from an object, choose `Whole value` or an object under `Field from unit.yml` in `Selected I/O`. Select `Time series` or `Bars over time`, then open `Settings` → `X transformation` → `Formula`. The formula reads numeric fields from the selected object in each sample. For the whole `state` object, `100 * (memory.ram_size - memory.ram_free) / memory.ram_size` gives RAM usage in percent. If you select `memory` itself, use `100 * ($.ram_size - $.ram_free) / $.ram_size`. Turn off `Last value only` to plot the available history.

Use `Insert field` below the formula to find numeric fields from the source schema and insert a path at the cursor. When a tile uses multiple object sources, the list shows paths available in every selected object. For a numeric source, `Insert N` inserts the input value variable.

A histogram shows the distribution of numbers, including array elements. A pie chart uses the numbers in each source's latest value. It accepts individual numbers, array elements and numeric object fields. The numbers must be nonnegative and use the same unit, with at least one positive value.

Numeric chart settings offer automatic colors, a single color or a gradient. Choose colors from the palette or enter `#RRGGBB` codes. A gradient runs from the color at the minimum to the color at the maximum. Histograms use sample count per bin, heatmaps use sample density and hourly heatmaps use the mean value for each hour.

In a sample table, log or text tile, you can choose whether to show timestamps and source names. New tiles hide source names by default. A time series has a separate setting for the tooltip timestamp. Logs show local time to the second, the level and the message. Nested JSON and YAML values are displayed with indentation.

Choose `Add` → `Controls` and select an input on the Devices tab. You can control any input you have permission to use, including inputs without DataPipe. Configure buttons, a switch, an option selector, a numeric slider or a message field on the Commands tab. The editor uses named `examples` from `unit.yml` to suggest ready-to-send buttons and uses the schema to suggest options and ranges. The message field accepts JSON, text or bytes in HEX and Base64 according to the input. The preview lets you try controls without sending commands.

New command buttons get distinct colors automatically. You can change each color in Settings. On desktop you can assign a global keyboard shortcut to a button or option. Closing the window keeps the desktop client running in the background. The tile briefly highlights when the server accepts a command. Use a feedback source to show the device’s actual state.

Choose `Add` → `Link` to link to a tile, an app screen or an HTTP(S) website. Website tiles display the site's icon when available. Choose `Add` → `Text block` for notes or labels you write yourself. The **Image** visualization displays the latest Base64 sample from DataPipe, including a selected string field in an object. Choose PNG or JPEG in the image settings. PNG is the default.

## Import and export

Open the dashboard settings menu and choose `Export` to download its full JSON file. Choose `Export panels` to select one or several tiles and save them in a separate JSON file. The file keeps the saved layout and panel settings.

- To create a dashboard from a full JSON file, choose `Import` in the dashboard catalog or in an open dashboard's settings.
- To add panels to an existing dashboard, choose `Import` in its settings and pick a panel file. You can also drop the file onto the dashboard.

On the original instance, import tries to reuse each I/O that your current account can access. When an I/O needs to be selected again, the tile shows `Connect I/O` and the saved topic and repository details when available. Select a compatible input or output to activate that tile.
