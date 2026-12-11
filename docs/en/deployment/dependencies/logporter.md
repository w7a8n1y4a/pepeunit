# Logporter

The `logporter` container collects container metrics through the Docker API. Prometheus scrapes `http://logporter:9333/metrics` for the Docker charts on the instance dashboard.
