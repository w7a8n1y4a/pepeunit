# Logporter

The `logporter` container collects container metrics through the Docker API. Two consumers use `http://logporter:9333/metrics`. Prometheus collects metrics for Docker charts on the instance dashboard, and the 1.6 server reads CPU, RAM, and network counters for the [instance resource history](/deployment/instance-settings#resources). Set the server's source address with `PU_LOGPORTER_URL`.
