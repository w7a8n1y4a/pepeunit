# Dashboards

A Pepeunit dashboard is published to [Grafana](/deployment/dependencies/grafana). It contains visualizations (`DashboardPanel`), each of which can read data from several IOs you own. `Dashboards` appears after signing in when the instance enables `pu_ff_grafana_integration_enable`. The data comes from [DataPipe](/user/datapipe/datapipe).

## Creating

1. Open `Dashboards` → `Add dashboard`, enter a name, and tap `Create dashboard`. Names use 4 to 20 ASCII letters, digits, `_`, `.`, or `-`.
2. Tap `Add panel` above the list on the dashboard page. Enter a title using the same rules, select a type, and tap `Create`.
3. On the panel page, tap `Connect a node`. Choose a Unit and a `UnitIO` with DataPipe enabled and configured.
4. On the same page, choose `Only last value` to show one value or `Value as JSON` to parse a value as JSON, when needed. Tap `Link`.
5. Return to the dashboard and tap `Send to Grafana`, then `Open in Grafana`.

`pu_datapipe_limit_unit_io_per_one_panel` caps the IOs per visualization. The default is 10. History depends on the pipeline policy. With `LastValue`, the datasource contains the last record.

## Working

The dashboard page shows the current sync status and time, the Grafana version, and the list of panels. After changing the dashboard structure, send it to Grafana again. Charts read data from active pipelines over the API. You sign in to Grafana [through Pepeunit](/development-pepeunit/mechanics/authentication#signing-in-to-grafana).

To remove an assignment, open the panel and select `Remove link` next to the node. `Delete dashboard` asks for confirmation and removes the dashboard and its visualizations.
