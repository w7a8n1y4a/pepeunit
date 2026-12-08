# Nginx

The `nginx` container provides a single HTTP entry point to Compose. It routes `/` to the [web client](/deployment/dependencies/frontend), `/api/v1`, `/docs`, and `/redoc` to the [Backend](/deployment/dependencies/backend), and `/grafana/` to [Grafana](/deployment/dependencies/grafana).

`make_env.py` generates its configuration from `data/nginx/nginx.conf.template`. The service listens on port 80 inside Compose. See [external proxy configuration](/deployment/nginx) for public HTTPS and the EMQX management API.
