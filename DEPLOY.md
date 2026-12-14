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

For production HTTPS, use `compose.production.yaml` and mount the real
certificate; see `00_api_services_containers/00_nginx_proxy/README.md`. The
default staging path is HTTP only on `studentportal.bynrobotics.com` /
port 80.