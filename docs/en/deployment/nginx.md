# Nginx configurations

The web client and API share the instance address. HTTP and MQTT are served on separate ports.

## Nginx Docker Compose

`make_env.sh` generates `data/nginx/nginx.conf` from its template. Nginx sends `/` to `frontend:80`, the API and documentation paths `/api/v1`, `/docs`, and `/redoc` to `pepeunit-http:5000` on a dedicated Compose network. Prometheus scrapes `/api/v1/metrics` directly on the Compose network. [Nginx template](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/data/nginx/nginx.conf.template)

The bundled Nginx allows 30 requests per second per IP address and 2000 requests per second total on the main API routes. The request body limit is 50 MiB. Nginx sends `X-Real-IP` from `172.29.65.2` on a dedicated Compose network. When [starting the Backend from the console](/deployment/dependencies/backend#starting-from-the-console), pass the address your proxy connects from in `--trusted-proxy`.

The web client can reach other instances through CORS. The proxy allows those requests without cookies. The client sends its token in an API header.

## Nginx Reverse Proxy

If the external Nginx runs on the same host, save `compose.public.yml` next to the [main Compose file](/deployment/docker/deploy). The example leaves plain MQTT on port 1883. Restrict its access to the device network or configure a separate TLS listener and set its port in `PU_MQTT_PORT`.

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

Include both files in `COMPOSE_FILE` for starting the stack, [backups, and restores](/deployment/docker/backup-update).

```bash
export COMPOSE_FILE=docker-compose.yml:compose.public.yml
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
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_read_timeout 3600s;
        proxy_buffering off;
        proxy_pass http://127.0.0.1:8080;
    }
}
```

For HTTP redirection, add a port 80 vhost that redirects to HTTPS while preserving any certificate validation route. Check the configuration with `nginx -t`, then check `/api/v1/openapi.json` and `/docs` on the instance address. The domain must resolve and be reachable from the containers.

In the internal Nginx template's `http` block, set `set_real_ip_from` to the address it sees from the external proxy and set `real_ip_header X-Forwarded-For`. When Docker publishes the port, the source can be the Compose network gateway. Regenerate the configuration and verify the client addresses in the logs.

## Nginx One Config

A single Nginx can provide TLS and routing if it can reach each upstream. Copy the routes from the standard template and preserve the original URI and `Host`, browser CORS handling, archive downloads, and request limits. Set `INSTANCE_URL` to the public instance origin. [Frontend configuration](/deployment/env-variables/frontend).

## EMQX API over HTTPS

Pass `--mqtt-management-origin https://mqtt.example.com` to the Backend startup command. Substitute the address from which the Backend reaches the proxy for `192.0.2.10`. Limit the management API and dashboard to administrators and the Backend.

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

Use `--mqtt-auth-origin` to pass the address the broker uses to reach the Backend. For TLS on device MQTT connections, configure the broker listener and the connection scheme in your [SDK](/developer/libraries/framework).
