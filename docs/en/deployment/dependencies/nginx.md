# Nginx

The `nginx` container receives requests on one port. It routes `/` to the [web client](/deployment/dependencies/frontend) and `/api/v1/` and `/docs` to the [Backend](/deployment/dependencies/backend). For federation between instances, Nginx forwards `/pepeunit.federation.v1.Federation/` using gRPC over HTTP/2.

`make_env.sh` generates its configuration from `data/nginx/nginx.conf.template`. The service listens on port 80 inside Compose. See [external proxy configuration](/deployment/nginx) for public HTTPS and the EMQX management API.
