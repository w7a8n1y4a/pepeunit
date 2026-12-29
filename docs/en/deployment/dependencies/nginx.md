# Nginx

The `nginx` container receives requests on one port. `make_env.sh` generates its configuration from `data/nginx/nginx.conf.template`. The service listens on port 80 inside Compose.

| Path | Destination |
| --- | --- |
| `/` | [Web client](/deployment/dependencies/frontend) |
| `/api/v1/`, `/docs` | [Backend](/deployment/dependencies/backend). Check `/docs` and `/api/v1/openapi.json` in the browser |
| `/pepeunit.federation.v1.Federation/` | Server-to-server gRPC over HTTP/2 |
| `/metrics`, `/api/v1/metrics`, `/api/v1/mqtt/auth` | External requests receive `404`. Monitoring and broker traffic stay internal |

See [external proxy configuration](/deployment/nginx) for public HTTPS and the EMQX management API.

## After editing the template

On a running stack, generate the file and test its syntax.

```bash
bash make_env.sh
docker compose exec -T nginx nginx -t
```

If the check succeeds, run `docker compose restart nginx`.

If Nginx fails to start, inspect `docker compose logs --tail=100 nginx`. Confirm that `data/nginx/nginx.conf` is a regular file and that `frontend` and `backend` are reachable on their networks.
