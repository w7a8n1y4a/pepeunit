# Install Docker and Compose

## Server requirements

[Deploying Pepeunit](/deployment/docker/deploy) requires Docker Engine, a Docker Compose plugin that supports `!override` and `!reset`, Git, Bash 4.3 or later, and standard Linux utilities. Docker must be able to run the images for the host architecture, including [ClickHouse](/deployment/dependencies/clickhouse).

## Install Docker

On Linux, follow the Docker Engine instructions for your distribution and start the Docker service. On macOS and Windows, Docker Desktop can be used for local development. [Docker Engine documentation](https://docs.docker.com/engine/install/)

## Install Docker Compose

On Linux, use the Compose plugin. Docker Desktop includes it. Check the Engine and plugin versions.

```bash
docker version
docker compose version
```

[Install Compose](https://docs.docker.com/compose/install/)

## Shell and Git

Run `make_env.sh` with Bash 4.3 or later and standard Linux utilities, including `sha256sum` from coreutils and `flock` from util-linux. Install Git to clone and update the deployment repository. Install the `acl` package on the host. The script uses `setfacl` to grant the Backend (UID `10001`) read access to `identity.pem`.

```bash
bash --version
git --version
setfacl --version
```
