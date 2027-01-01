# Dashboards

Open **Dashboards** after signing in on an instance with [DataPipe](/user/datapipe/datapipe) enabled.

A dashboard can hold up to 32 tiles with readings, commands, links and notes. One tile can read multiple inputs and outputs.

- **1.7–1.8**. Choose I/Os from your own Units. A [link](/user/links) can forward new messages from another user's output to your input. Configure DataPipe on that input to display them.
- **1.6**. You can also use another owner’s source if the device is visible to you and you have access to its I/O.

## Creating a dashboard

For one Unit, start with the layout generated from its card. Build a dashboard manually to combine devices on one screen.

### From a Unit card

Open a Unit you created and choose `Create dashboard` to generate a separate, editable dashboard from its selected `unit.yml`.

- It starts with a six-hour range and a 30-second refresh.
- Standard commands sit next to the latest state, RAM usage and log history.
- Below them, buttons from named input `examples` come first, followed by the latest values of the Unit's outputs.

### From scratch

1. Open `Dashboards` → `Add dashboard` and enter a name.
2. Choose `Add` → `Chart` and enter the tile name.
3. In `Devices`, find a device by name. Use the arrows to page through results. In 1.6, the owner filter switches between your own and other devices.
4. Expand a device and select the topics. Within each device, you can search and page through accessible I/Os with DataPipe configured.
5. In `Selected I/O`, choose object fields from `unit.yml` and how to read each source.
6. Use `Settings` to configure display, colors, units and range.

:::tip
Select `DataPipe` next to an I/O you own to open its settings. Go back to continue editing the tile.
:::

7. Choose the chart type above the preview and check the result. Select `Add` for a new tile or `Apply` for an existing one.
8. In edit mode, drag a tile by its body to move it. Drag an edge or corner to resize it.
9. Choose `Done` to save the dashboard.

**First chart**

For your first chart, choose a numeric output such as `temperature` with `NRecords` history. Select **Time series** and turn off **Last value only**.

After a few readings, check for points in the selected time range.

## Editing and refreshing
You can change the name and tile layout separately. One refresh interval applies to the whole dashboard.
Save the layout with `Done` before renaming a dashboard. You can refresh readings on a saved dashboard at any time.

### Renaming

1. Save or cancel any layout edits first.
2. To change the name, select the pencil on a dashboard card or choose `Dashboard settings` → `Rename` on an open dashboard.
3. Enter a name of 1 to 120 characters that is unique among your dashboards and choose `Save`.

The tiles, settings and dashboard links stay intact.

- If the name is taken, enter a different one and save again.
- If another tab changed the dashboard, make a note of your edits before cancelling your draft. Reload the latest dashboard and reapply them.

### Refresh and zoom

The time range and refresh interval apply to the entire dashboard. Select Refresh to load the data immediately. The control to its right shows the interval.

| Action | Control |
| --- | --- |
| Zoom the canvas | Hold `Ctrl` and scroll over the canvas. Outside it, the browser zooms the page |
| Pan horizontally | Use the horizontal wheel or hold `Shift` and scroll with the main wheel |
| Center charts, zoom, fit charts to the screen or enter fullscreen | Buttons in the lower right |

To delete a dashboard, open its settings and confirm the deletion.

Dashboard cards in the list and search show miniature layouts with illustrative charts and controls. Open a card to view the dashboard's live data.

## Sources and calculations

A tile uses the type and unit from `unit.yml`.

- The automatic range follows the readings in the selected period. You can set your own limits and unit in the tile settings.
- The time axis uses DataPipe timestamps and shows local time.
- `Last value only` reads the most recent stored record.
- The count shows the number of DataPipe records in the selected period.

### Transforming numbers

- **Units**. In the settings of a numeric chart, select `Convert units` to convert the source unit to a compatible UCUM unit, such as `Pa` to `mm[Hg]` or `K` to `Cel`.
- **Formula**. Select `Formula` to transform each displayed sample, using `N` for the input value. For example, enter `(N - 1) / (N + 1)` or `sqrt(N) * 10`.

Use the X field for an ordinary chart and configure X and Y independently on an XY chart. Undefined results leave gaps. Set manual range limits in displayed units.

The client transforms the values when drawing the chart. The original DataPipe records stay unchanged.

### Calculating from an object

1. To plot a calculation from an object, choose `Whole value` or an object under `Field from unit.yml` in `Selected I/O`.
2. Select `Time series` or `Bars over time`, then open `Settings` → `X transformation` → `Formula`.

The formula reads numeric fields from the selected object in each sample. For example, the formula for the percentage of RAM in use depends on the selected object.

| Selection | Formula |
| --- | --- |
| Whole `state` | `100 * (memory.ram_size - memory.ram_free) / memory.ram_size` |
| The `memory` object | `100 * ($.ram_size - $.ram_free) / $.ram_size` |

Turn off `Last value only` to plot the available history.

- Use `Insert field` below the formula to find numeric fields from the source schema and insert a path at the cursor. When a tile uses multiple object sources, the list shows paths available in every selected object.
- For a numeric source, `Insert N` inserts the input value variable.

## Choosing a visualization

A histogram shows the distribution of numbers, including array elements.

A pie chart uses the numbers in each source's latest value. It accepts individual numbers, array elements and numeric object fields.

The numbers must be nonnegative and use the same unit, with at least one positive value.

### Colors and gradients

Numeric chart settings offer automatic colors, a single color or a gradient. Choose colors from the palette or enter `#RRGGBB` codes.

A gradient runs from the color at the minimum to the color at the maximum.

| Chart | Value used for the color |
| --- | --- |
| Histogram | Sample count per bin |
| Heatmap | Sample density |
| Hourly heatmap | Mean value for the hour |

### Labels and timestamps

- In a sample table, log or text tile, you can choose whether to show timestamps and source names. New tiles hide source names by default.
- A time series has a separate setting for the tooltip timestamp.
- Logs show local time to the second, the level and the message. Nested JSON and YAML values are displayed with indentation.

## Device controls

1. Choose `Add` → `Controls` and select an input on the Devices tab. You can control any input you have permission to use, including inputs without DataPipe.
2. Configure buttons, a switch, an option selector, a numeric slider or a message field on the Commands tab.
3. Check the suggested commands. The editor uses named `examples` from `unit.yml` to suggest ready-to-send buttons and uses the schema to suggest options and ranges.
4. For a message field, enter JSON, text or bytes in HEX or Base64 as required by the input.
5. Test the controls in the preview. Commands stay local in the preview.

- **Colors**. New command buttons get distinct colors automatically. You can change each color in Settings.
- **Keyboard shortcuts**. On desktop you can assign a global keyboard shortcut to a button or option. Closing the window keeps the desktop client running in the background.
- **Confirmation**. The tile briefly highlights when the server accepts a command. Use a separate tile for the device's reported state.

### Relay example

1. For a `bool` input, choose a switch and set the messages to `false` and `true`, labelled “Off” and “On”.
2. If the device publishes the relay position on `relay_state`, display the latest value of that output in a tile next to the switch.
3. Test the switch in the preview, save the dashboard and then verify the device's response.

## Links, notes and images

- Choose `Add` → `Link` to link to a tile, an app screen or an HTTP(S) website. Website tiles display the site's icon when available.
- Choose `Add` → `Text block` for notes or labels you write yourself.
- The **Image** visualization displays the latest Base64 sample from DataPipe, including a selected string field in an object. Choose PNG or JPEG in the image settings. PNG is the default.

## Import and export

Use a full dashboard file to copy a layout. To reuse just part of it on a different dashboard, select individual tiles.

### Export to JSON

Choose an option in the dashboard settings.

- `Export` saves the entire dashboard.
- `Export panels` saves one or more selected tiles in a separate JSON file.

The file keeps the saved layout and panel settings.

The file size limit is 2 MiB. Measurement history stays in DataPipe. Before sharing the file, check addresses, notes and command payloads.

### Import from JSON

- To create a dashboard from a full JSON file, choose `Import` in the dashboard list or in an open dashboard's settings.
- To add panels to an existing dashboard, choose `Import` in its settings and pick a panel file. You can also drop the file onto the dashboard.

On the original instance, import tries to reuse each I/O that your current account can access.

When an I/O needs to be selected again, the tile shows `Connect I/O` and the saved topic and repository details when available. Select a compatible input or output to activate that tile.

## If a dashboard has no data

- **Empty tile**. Open DataPipe for the selected I/O. Check that processing is on and there are records in the chosen period. `LastValue` provides only the latest record.
- **Gaps in a chart**. Check that every message includes the chosen field. When testing a formula, rule out division by zero and compare the result with the original value.
- **Cannot reconnect after import**. Choose a topic with the right direction and type. For a control input, check that it accepts all the saved commands.
