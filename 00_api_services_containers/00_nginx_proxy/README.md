# Student gateway

Set `APP_ENV` in the root `.env`, then run `./deploy.sh`. Compose selects the matching port and volume settings. The nginx entrypoint renders the matching server template.

| APP_ENV | Public address | Ports |
|---|---|---|
| development | http://localhost (or the machine's IP address) | HTTP 80 only |
| staging | http://studentportal.bynrobotics.com | HTTP 80 only |
| production | https://learn.romdynamics.com | HTTPS 443, HTTP 80 redirects to the fixed HTTPS host |

For a development machine, run `./deploy_development_machine.sh`. It selects the
domain-free `default-development.conf.template`; set `DEV_HTTP_PORT` in `.env`
if port 80 is already in use.

For a staging server, run `./deploy_staging_server.sh`. It forces
`APP_ENV=staging` even if `.env` was previously set to another mode.

Use test credentials and sample receipts on HTTP staging. Set DNS separately. Before production, install the server certificate chain and private key at `certs/learn.romdynamics.com/fullchain.pem` and `certs/learn.romdynamics.com/privkey.pem` or set `SSL_CERT_HOST` and `SSL_KEY_HOST` to their absolute paths. Production mounts them read-only and requires both files.

From the repository root, check the port bindings without changing the running stack.

```bash
docker compose config --quiet
APP_ENV=development docker compose config --quiet
APP_ENV=production docker compose config --quiet
curl -f -H 'Host: studentportal.bynrobotics.com' http://localhost/api/pcd/rate
```

`proxy_locations.conf` routes courses, authentication, payments, wallet and PCD requests. Only the Telegram health endpoint is public. The payment decision endpoint for Telegram is internal. The admin console and all `/api/admin/*` routes are not exposed here: they are reachable only through `09_tailscale_vpn_tunnel` -> `02_admin_landing_webapp`.
