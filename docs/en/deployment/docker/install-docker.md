# Install Docker and Compose

## Server requirements

[Deploying Pepeunit](/deployment/docker/deploy) requires Docker Engine, a Docker Compose plugin that supports `!override` and `!reset`, Python 3, and Git. Docker must be able to run the images for the host architecture, including [ClickHouse](/deployment/dependencies/clickhouse).

## Install Docker

On Linux, follow the Docker Engine instructions for your distribution and start the Docker service. On macOS and Windows, Docker Desktop can be used for local development. [Docker Engine documentation](https://docs.docker.com/engine/install/)

## Install Docker Compose

On Linux, use the Compose plugin. Docker Desktop includes it. Check the Engine and plugin versions.

```bash
docker version
docker compose version
```

[Install Compose](https://docs.docker.com/compose/install/)

## Install Python and Git

Install `python3` and `git` from your distribution's repositories. The deployment repository uses Python to run `make_env.py`.

```bash
python3 --version
git --version
```
