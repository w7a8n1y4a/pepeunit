# Dashboards

A Pepeunit dashboard is published to [Grafana](/deployment/dependencies/grafana). It contains visualizations (`DashboardPanel`), each of which can read data from several IOs you own. `Dashboards` appears after signing in when the instance enables `pu_ff_grafana_integration_enable`. The data comes from [DataPipe](/user/datapipe/datapipe).

## Creating

1. Open `Dashboards` → `Add dashboard`, enter a name, and tap `Create dashboard`. Names use 4 to 20 ASCII letters, digits, `_`, `.`, or `-`.
2. In the dashboard open `Panels` → `Add`. Enter a title using the same rules, select the `Type`, and tap `Create`.
3. In the panel, open `Inputs and outputs` → `Add` and choose your Unit and a `UnitIO` with DataPipe enabled and configured.
4. Before tapping `Link`, choose `Only last value` to show one value or `Value as JSON` to parse a value as JSON, when needed.
5. Return to the dashboard and tap `Send to Grafana`, then `Open in Grafana`.

`pu_datapipe_limit_unit_io_per_one_panel` caps the IOs per visualization. The default is 10. History depends on the pipeline policy. With `LastValue`, the datasource contains the last record.

## Working

`Information` shows sync status and time and the Grafana version. After changing the dashboard structure, send it to Grafana again. Charts read data from active pipelines over the API. You sign in to Grafana [through Pepeunit](/development-pepeunit/mechanics/authentication#signing-in-to-grafana).

To remove an assignment, open the panel, select `Inputs and outputs`, and tap the linked IO. This removes it from the visualization. `Delete dashboard` asks for confirmation and removes the dashboard and its visualizations.
