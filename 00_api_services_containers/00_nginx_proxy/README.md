# nginx proxy (staging / production)

This container is the public gateway. It renders one nginx config from a
template based on `APP_ENV`, so the same image works for both environments.

## Environments

| Environment | `APP_ENV` | Host | Port / scheme |
| --- | --- | --- | --- |
| Staging | `staging` (default) | `studentportal.bynrobotics.com` | HTTP 80 only |
| Production | `production` | `learn.romdynamics.com` | HTTP 80 redirects to HTTPS 443 |

The hostnames and certificate paths live in one place: `.env` (or the shell
environment). The nginx templates themselves do not contain either hostname.

```bash
# .env
APP_ENV=staging
STAGING_DOMAIN=studentportal.bynrobotics.com
PRODUCTION_DOMAIN=learn.romdynamics.com
```

For production, use `compose.production.yaml`, which selects `APP_ENV=production`,
adds port 443, and mounts the certificate at the path the template expects.
Either place the files at the default paths or point Compose at them:

```bash
# Default: ./certs/learn.romdynamics.com/fullchain.pem and privkey.pem
docker compose -f compose.yaml -f compose.production.yaml up -d

# Or with Let's Encrypt paths:
SSL_CERT_HOST=/etc/letsencrypt/live/learn.romdynamics.com/fullchain.pem \
SSL_KEY_HOST=/etc/letsencrypt/live/learn.romdynamics.com/privkey.pem \
docker compose -f compose.yaml -f compose.production.yaml up -d
```

The container exits with a clear error if production is selected and either
certificate file is missing, so a bad deploy fails before nginx starts.

## Local staging check

Add `studentportal.bynrobotics.com` to your hosts file, or use the container
port directly with a `Host` header:

```bash
docker compose up -d
curl -H 'Host: studentportal.bynrobotics.com' http://localhost/
curl -H 'Host: studentportal.bynrobotics.com' http://localhost:18080/
```

## Production check

```bash
curl -I http://learn.romdynamics.com/          # expect 301 to https://
curl -I https://learn.romdynamics.com/         # expect 200/302 from the app
```

The shared proxy routes are in `proxy_locations.conf`; the staging and
production server blocks are `default-staging.conf.template` and
`default-production.conf.template`. `entrypoint.sh` renders the selected
template with `envsubst` and then starts nginx.