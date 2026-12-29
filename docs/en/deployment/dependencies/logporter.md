# Logporter

The `logporter` container collects container metrics through the Docker API. Prometheus scrapes `http://logporter:9333/metrics` for the Docker charts on the instance dashboard.

:::warning
Compose mounts `/var/run/docker.sock`. Access to this socket grants extensive control over the host. Use a trusted image and keep port `9333` within the Compose network.
:::

## If only the Docker tab is empty

```bash
docker compose ps -a logporter
docker compose logs --tail=100 logporter
```

Inspect the `logporter:9333` target in [Prometheus](/deployment/dependencies/prometheus). [Alloy](/deployment/dependencies/alloy) handles text logs.
