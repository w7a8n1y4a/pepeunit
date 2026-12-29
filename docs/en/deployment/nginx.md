# Nginx configurations

The web client and API share the instance address. HTTP and MQTT are served on separate ports.

## Nginx Docker Compose

`make_env.sh` generates `data/nginx/nginx.conf` from its template. [Nginx template](https://git.pepemoss.com/pepe/pepeunit/pepeunit_deploy/-/blob/master/data/nginx/nginx.conf.template)

| Path | Destination |
| --- | --- |
| `/` | `frontend:80` |
| REST API `/api/v1/` and Swagger UI `/docs` | `pepeunit-http:5000` on a dedicated Compose network |
| `/api/v1/metrics` | Prometheus scrapes metrics directly over the Compose network |

### Limits and client IP

- The bundled Nginx allows 30 requests per second per IP address and 2000 requests per second total on the main API routes.
- The REST request body limit is 50 MiB.
- The template limits concurrent connections per IP to 20.

Nginx sends `X-Real-IP` from `172.29.65.2` on a dedicated Compose network. When [starting the Backend from the console](/deployment/dependencies/backend#starting-from-the-console), pass the address your proxy connects from in `--trusted-proxy`.

:::tip
For `429`, compare Nginx and Backend logs. A `limiting requests` or `limiting connections` entry identifies the proxy limit. Backend [REST limits](/deployment/instance-settings#rest) apply separately. If two proxies are involved, check that client addresses appear in the Nginx log.
:::

### Browser requests

- The browser sends the user JWT in `x-auth-token`. For cross-origin requests, Nginx handles `OPTIONS` and returns `204` with CORS headers.
- Keep buffering disabled for `/api/v1/notifications/stream`.
- The paths `/redoc` and `/docs/oauth2-redirect` return `404`.

### gRPC

For [federation](/development-pepeunit/mechanics/federation), Nginx forwards `/pepeunit.federation.v1.Federation/` to the same Backend using `grpc_pass` over HTTP/2. `Exchange` is a bidirectional stream. The server limits individual messages, so the gRPC location removes the request size limit for the stream as a whole.

### File transfer and notification timeouts

With a custom configuration keep the separate rules for `/api/v1/account/export`, `/api/v1/account/import` and `/api/v1/units/{uuid}/env/override`. The template disables request buffering on those paths and allows up to 1800 seconds between reads.

The notification stream allows 3600 seconds. A shorter outer proxy timeout can interrupt these requests.

## Nginx Reverse Proxy

### Compose ports

If the external Nginx runs on the same host, save `compose.public.yml` next to the [main Compose file](/deployment/docker/deploy).

:::warning
The example leaves plain MQTT on port 1883. Restrict its access to the device network or configure a separate TLS listener and set its port in `PU_MQTT_PORT`.
:::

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

1. Include both files in `COMPOSE_FILE` for starting the stack, [backups, and restores](/deployment/docker/backup-update).
2. Before startup, prepare the [settings file](/deployment/docker/deploy#settings-file) with `PU_SECURE=True`.
3. If you have local Compose overrides, include them in the project’s file list.

```bash
export COMPOSE_FILE=docker-compose.yml:compose.public.yml
bash make_env.sh
docker compose config --quiet
docker compose up -d
```

### TLS configuration

Before starting, check that you have certificates for your domains, with `PU_DOMAIN=unit.example.com` and `PU_SECURE=True`. Substitute your own domains and certificate paths.

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name unit.example.com;
    ssl_certificate /etc/letsencrypt/live/unit.example.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/unit.example.com/privkey.pem;
    client_max_body_size 50m;

    location ^~ /pepeunit.federation.v1.Federation/ {
        client_max_body_size 0;
        client_body_timeout 3h;
        send_timeout 3h;
        grpc_connect_timeout 10s;
        grpc_read_timeout 3h;
        grpc_send_timeout 3h;
        grpc_socket_keepalive on;
        grpc_set_header Host $host;
        grpc_set_header X-Real-IP $remote_addr;
        grpc_set_header X-Forwarded-For $remote_addr;
        grpc_set_header X-Forwarded-Proto $scheme;
        grpc_pass grpc://127.0.0.1:8080;
    }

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

1. For HTTP redirection, add a port 80 vhost that redirects to HTTPS while preserving any certificate validation route.
2. Check the configuration with `nginx -t`, then check `/api/v1/openapi.json` and `/docs` on the instance address.
3. The domain must resolve and be reachable from the containers.

### Trusted proxy address

1. In the internal Nginx template's `http` block, set `set_real_ip_from` to the address it sees from the external proxy and set `real_ip_header X-Forwarded-For`. When Docker publishes the port, the source can be the Compose network gateway.
2. Trust only the proxy address in `set_real_ip_from`.
3. If changing the `api_proxy` subnet, match the static Nginx container IP to `--trusted-proxy` in the Backend command.
4. Regenerate the configuration and verify the client addresses in the logs.

### Checking routes

After a successful `nginx -t`, apply the changes on the external Nginx. The first request requires curl with HTTP/2 support. Substitute the instance and web client addresses.

```bash
ORIGIN=https://unit.example.com
curl -fsS -o /dev/null -w '%{http_code} HTTP/%{http_version}\n' --http2 "$ORIGIN/api/v1/openapi.json"
curl -i -X OPTIONS "$ORIGIN/api/v1/notifications/stream" \
  -H 'Origin: https://client.example.com' \
  -H 'Access-Control-Request-Method: GET' \
  -H 'Access-Control-Request-Headers: x-auth-token'
docker compose logs --tail=100 nginx backend
```

- Expect `200 HTTP/2` for the schema and `204` allowing `X-Auth-Token` on the `OPTIONS` request.
- For `405`, check the route through both proxies and the generated file.

#### Polling over gRPC

1. To test gRPC, use [moderation](/development-pepeunit/mechanics/federation#what-an-admin-can-do) on another server to scan this public instance.
2. Verify the updated peer information and key fingerprint.

If Swagger works but scans fail, check the certificate chain, HTTP/2 on both proxies, `grpc_pass` and the trailing `/` on the route. Both stream directions must work for a long-lived `Exchange`.

## Nginx One Config

A single Nginx can provide TLS and routing if it can reach each upstream.

1. Copy the REST and gRPC routes with their respective proxy directives from the standard template and preserve the original URI and `Host`, browser CORS handling, archive downloads, and request limits.
2. Set `INSTANCE_URL` to the public instance origin. [Frontend configuration](/deployment/env-variables/frontend).

## EMQX API over HTTPS

1. Pass `--mqtt-management-origin https://mqtt.example.com` to the Backend startup command.
2. Substitute the address from which the Backend reaches the proxy for `192.0.2.10`.
3. Limit the management API and dashboard to administrators and the Backend.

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

- Use `--mqtt-auth-origin` to pass the address the broker uses to reach the Backend.
- For TLS on device MQTT connections, configure the broker listener and the connection scheme in your [SDK](/developer/libraries/framework).
