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

For a staging server, run `./deploy_staging_server.sh`. It selects the staging
nginx config for `studentportal.bynrobotics.com` on HTTP port 80, without SSL,
regardless of the existing `APP_ENV` or `STAGING_DOMAIN` values in `.env`.

To tear a stack down, run `./undeploy_staging_server.sh` or
`./undeploy_development_machine.sh`. Each removes its containers and the Compose
network but keeps the named volumes, so a later deploy restores the same data.
Use `--volumes` to delete the data (requires typing `DELETE` to confirm) and
`--images` to drop the locally built images. All scripts target the same Compose
project name (`romdynamics-phase1`), so do not run an undeploy script on an
installation that also hosts another environment's containers.

Container names are `<env>_<folder>` (`staging_` in the staging script,
`development_` in the development script, no prefix for a manual run).
Images follow `romrobotics/academy:<folder>`.

The gateway resolves its upstream service names when nginx starts. If you
recreate a backend container on its own, also recreate `00_nginx_proxy` so it
picks up the new container IP; otherwise stale DNS shows 404/502 responses.

See [Phase 6 operations](PHASE6.md) for administrator setup, private receipt storage and mock testing.
