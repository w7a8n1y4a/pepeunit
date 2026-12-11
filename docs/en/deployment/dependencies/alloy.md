# Alloy

The `alloy` container ships Docker logs from the Compose project to [Loki](/deployment/dependencies/loki). Its configuration is in `data/alloy/config.alloy`. The `job` label identifies the container and `app="backend"` identifies server logs for grouped search and the daily error report. The `pepeunit_stack="true"` label scopes Docker log search to Pepeunit services. The `alloy_data` volume stores read positions.
