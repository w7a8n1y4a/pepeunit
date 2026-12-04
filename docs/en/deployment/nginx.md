# Nginx configurations

The web client, API, and Grafana share the instance address. HTTP and MQTT are served on separate ports.

## Nginx Docker Compose

`make_env.py` generates `data/nginx/nginx.conf` from its template. It routes `/` to `frontend:80`, `/pepeunit` to `backend:5000`, and `/grafana/` to `grafana:3000`. It preserves the Backend prefix for paths including `/pepeunit/docs` and `/pepeunit/api/v1`. The `frontend` container serves static assets and app routes. [Nginx template](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/data/nginx/nginx.conf.template)

## Nginx Reverse Proxy

If the external Nginx runs on the same host, save `compose.public.yml` next to the [Compose files](/deployment/docker/deploy#compose-file-for-16). The example leaves plain MQTT on port 1883. Restrict its access to the device network or configure a separate TLS listener and set its port in `PU_MQTT_PORT`.

```yaml
services:
  nginx:
    ports: !override
      - "127.0.0.1:8080:80"
  emqx:
    ports: !override
      - "127.0.0.1:18083:18083"
      - "1883:1883"
```

Include the third file in `COMPOSE_FILE` for starting the stack, [backups, and restores](/deployment/docker/backup-update).

```bash
export COMPOSE_FILE=docker-compose.yml:compose.1.6.yml:compose.public.yml
docker compose config --quiet
docker compose up -d
```

Before starting, check that you have certificates for your domains, with `PU_DOMAIN=unit.example.com` and `PU_SECURE=True`. Substitute your own domains and certificate paths.

```nginx
server {
    listen 443 ssl;
    server_name unit.example.com;
    ssl_certificate /etc/letsencrypt/live/unit.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/unit.example.com/privkey.pem;
    client_max_body_size 50m;

    location / {
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_read_timeout 3600s;
        proxy_buffering off;
        proxy_pass http://127.0.0.1:8080;
    }
}
```

For HTTP redirection, add a port 80 vhost that redirects to HTTPS while preserving any certificate validation route. Check the configuration with `nginx -t`, then check `/pepeunit/api/v1/instances/current`, Swagger, and `/grafana/` on the instance address. The domain must resolve and be reachable from the containers.

## Nginx One Config

A single Nginx can provide TLS and routing if it can reach each upstream. Copy the routes from the standard template and preserve the original URI and `Host`, browser CORS handling, archive downloads, request limits, and `/grafana/` access. The web client needs an `INSTANCE_URL` with the public API URL. [Frontend configuration](/deployment/env-variables/frontend).

## EMQX API over HTTPS

With `PU_MQTT_SECURE=True`, the Backend connects to the management API at `https://PU_MQTT_HOST` on port 443. This example uses `PU_MQTT_HOST=mqtt.example.com`. Substitute the address from which the Backend reaches the proxy for `192.0.2.10`. Limit the management API and dashboard to administrators and the Backend.

```nginx
server {
    listen 443 ssl;
    server_name mqtt.example.com;
    ssl_certificate /etc/letsencrypt/live/mqtt.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/mqtt.example.com/privkey.pem;

    location / {
        allow 192.0.2.10;
        deny all;
        proxy_set_header Host $host;
        proxy_pass http://127.0.0.1:18083;
    }
}
```

The broker calls the Pepeunit authorization API at the instance address. HTTPS for the management API does not configure TLS for device MQTT connections. Check the connection scheme supported by your [SDK](/developer/libraries/framework).
