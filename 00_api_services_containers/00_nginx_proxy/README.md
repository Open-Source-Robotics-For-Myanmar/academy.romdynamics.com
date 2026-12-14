# Student gateway

Set `APP_ENV` in the root `.env`, then run `./deploy.sh`. Compose selects the matching port and volume settings. The nginx entrypoint renders the matching server template.

| APP_ENV | Public address | Ports |
|---|---|---|
| staging | http://studentportal.romdynamics.com | HTTP 80 only |
| production | https://learn.romdynamics.com | HTTPS 443, HTTP 80 redirects to the fixed HTTPS host |

Use test credentials and sample receipts on HTTP staging. Set DNS separately. Before production, install the server certificate chain and private key at `certs/learn.romdynamics.com/fullchain.pem` and `certs/learn.romdynamics.com/privkey.pem` or set `SSL_CERT_HOST` and `SSL_KEY_HOST` to their absolute paths. Production mounts them read-only and requires both files.

From the repository root, check the port bindings without changing the running stack.

```bash
docker compose config --quiet
APP_ENV=production docker compose config --quiet
curl -f -H 'Host: studentportal.romdynamics.com' http://localhost/api/pcd/rate
```

`proxy_locations.conf` routes courses, authentication, payments, wallet and PCD requests. Only the Telegram health endpoint is public. The payment decision endpoint for Telegram is internal.
