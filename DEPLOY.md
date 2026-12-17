# Deploy / test on another server

Requirements: Git, Docker Engine, and Docker Compose v2.

```bash
git clone <this-repo>
cd academy.romdynamics.com
./deploy.sh
```

`deploy.sh` does the whole deploy in one command:

1. creates `.env` from `.env.example` if it does not exist;
2. builds all images (`--build`);
3. runs `docker compose up -d`;
4. prints `docker compose ps`.

Do not use plain `docker compose up -d` on an existing server for a code/image
change unless you have built the images: Compose can reuse the old image, which
is what makes an old nginx/Flutter image keep failing its healthcheck. On a
fresh clone there are no local images, but `--build` is still the reliable
command for a `git pull` deploy.

Equivalent explicit command:

```bash
docker compose up -d --build
```

## Environment

Set `APP_ENV=staging` for http://studentportal.bynrobotics.com on port 80. Staging uses nginx over plain HTTP and does not require SSL certificates. For HTTPS, prepare the certificate files described in [the gateway guide](00_api_services_containers/00_nginx_proxy/README.md), set `APP_ENV=production`, then run the same `./deploy.sh` command. Both modes use the host's configured PostgreSQL volume. Use separate installations and credentials for real and test data.

For development on a machine without domain or DNS setup, run
`./deploy_development_machine.sh`. It serves HTTP on port 80 as the default
nginx site; use `http://localhost` on that machine or `http://<machine-ip>` from
another device. Set `DEV_HTTP_PORT` in `.env` if port 80 is already occupied.

For a staging server, run `./deploy_staging_server.sh`. This is the
development/test one-command setup:

1. creates `.env` from `.env.example` when it is missing — no manual copying;
2. updates the passwords inside existing database volumes to match `.env`;
3. starts `development_01_postgres_sql_database` and
   `development_13_admin_postgres_sql_database` alongside the staging stack,
   in their own Compose project (`romdynamics-phase1-dev-db`) with their own
   volumes, and seeds them from the staging databases;
4. deploys the full staging stack over HTTP on port 80, without SSL.

The defaults in `.env.example` are for development/test servers only. For a
production install, replace every password and secret before the first deploy
and keep a private copy of `.env`. If an admin database is unreadable (damaged
catalog), the script rebuilds it from `.env` and seeds the administrator from
`ADMIN_EMAIL` / `ADMIN_PASSWORD`.

To tear a stack down, run `./undeploy_staging_server.sh` or
`./undeploy_development_machine.sh`. Each removes its containers and the Compose
network but keeps the named volumes, so a later deploy restores the same data.
Use `--volumes` to delete the data (requires typing `DELETE` to confirm) and
`--images` to drop the locally built images. The staging stack uses project
`romdynamics-phase1`; the development databases started by `./deploy_staging_server.sh`
use `romdynamics-phase1-dev-db`. Remove those with:

```bash
docker compose -f compose.dev-databases.yaml down --volumes
```

Container names are `<env>_<folder>` (`staging_` in the staging script,
`development_` in the development script, no prefix for a manual run).
Images follow `romrobotics/academy:<folder>`.

The gateway resolves its upstream service names when nginx starts. If you
recreate a backend container on its own, also recreate `00_nginx_proxy` so it
picks up the new container IP; otherwise stale DNS shows 404/502 responses.

See [Phase 6 operations](PHASE6.md) for administrator setup, private receipt storage and mock testing.
