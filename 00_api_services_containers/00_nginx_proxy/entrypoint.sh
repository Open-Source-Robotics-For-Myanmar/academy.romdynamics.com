#!/bin/sh
set -eu

APP_ENV="${APP_ENV:-staging}"
STAGING_DOMAIN="${STAGING_DOMAIN:-studentportal.bynrobotics.com}"
PRODUCTION_DOMAIN="${PRODUCTION_DOMAIN:-learn.romdynamics.com}"
SSL_CERT="${SSL_CERT:-/etc/ssl/certs/learn.romdynamics.com.crt}"
SSL_KEY="${SSL_KEY:-/etc/ssl/private/learn.romdynamics.com.key}"

export STAGING_DOMAIN PRODUCTION_DOMAIN SSL_CERT SSL_KEY

if [ "$APP_ENV" = "development" ]; then
    TEMPLATE=/opt/nginx/default-development.conf.template
elif [ "$APP_ENV" = "production" ]; then
    TEMPLATE=/opt/nginx/default-production.conf.template
    if [ ! -f "$SSL_CERT" ] || [ ! -f "$SSL_KEY" ]; then
        echo "production TLS files are missing: cert=$SSL_CERT key=$SSL_KEY" >&2
        exit 1
    fi
elif [ "$APP_ENV" = "staging" ]; then
    TEMPLATE=/opt/nginx/default-staging.conf.template
else
    echo "APP_ENV must be 'development', 'staging' or 'production' (got: $APP_ENV)" >&2
    exit 1
fi

envsubst '${STAGING_DOMAIN} ${PRODUCTION_DOMAIN} ${SSL_CERT} ${SSL_KEY}' \
    < "$TEMPLATE" > /etc/nginx/conf.d/default.conf

exec /docker-entrypoint.sh "$@"