# Install Docker and Compose

## Server requirements

For [Pepeunit deployment](/deployment/docker/deploy), prepare a Linux host with Docker and access to the image registry.

- Check the host architecture. All images, including [ClickHouse](/deployment/dependencies/clickhouse), must support it.
- Use a filesystem with ACL support. Allow space for databases, backups and temporary files.
- Use another Docker host for a second installation or a restore drill. The stack has fixed container names.

## Install Docker

On Linux, follow the Docker Engine instructions for your distribution and start the Docker service. On macOS and Windows, Docker Desktop can be used for local development. [Docker Engine documentation](https://docs.docker.com/engine/install/)

## Install Docker Compose

On Linux, install the Compose plugin with `!override` and `!reset` support. Docker Desktop includes the plugin. Check the Engine and plugin versions.

```bash
docker version
docker compose version
```

[Install Compose](https://docs.docker.com/compose/install/)

- Look for `Client` and `Server` in `docker version`. If only the client responds, check the Docker service and socket permissions.
- If Compose cannot recognize `!override`, update the plugin before configuring the [reverse proxy](/deployment/nginx#nginx-reverse-proxy).

## Shell and Git

| Tool | Purpose |
| --- | --- |
| Git | Clone and update the deployment repository |
| Bash 4.3+ | Run `make_env.sh` |
| `sha256sum`, `flock` | Standard utilities from `coreutils` and `util-linux` for the generator |
| `setfacl` from `acl` | Grant the Backend UID `10001` read access to `identity.pem` |

```bash
bash --version
git --version
setfacl --version
```

### Host checks

Run these checks on the Docker host.

```bash
command -v sha256sum flock tar awk curl
docker info --format '{{.OSType}}/{{.Architecture}}'
ls -l /proc/stat /proc/meminfo /proc/1/net/{dev,route,ipv6_route}
```

- **Metrics.** [Monitoring](/deployment/monitoring) uses `/proc` counters. If `ipv6_route` is missing, omit that mount from Compose.
- **Key.** Generation and validation require OpenSSL with ML-DSA-87 or access to the Backend image.
- **Permissions.** If `setfacl` reports `Operation not supported`, move the files to a disk with ACL support. Keep the private key inaccessible to other users.
