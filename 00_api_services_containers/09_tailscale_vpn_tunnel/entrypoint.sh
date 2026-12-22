#!/bin/sh
set -eu

STATE_DIR="${TS_STATE_DIR:-/var/lib/tailscale}"
HOSTNAME="${TAILSCALE_HOSTNAME:-romdynamics-academy-admin}"
AUTHKEY="${TAILSCALE_AUTHKEY:-${TS_AUTHKEY:-}}"
SERVE_TARGET="${TAILSCALE_SERVE_TARGET:-http://02_admin_landing_webapp:8080}"
SERVE_PORT="${TAILSCALE_SERVE_PORT:-443}"
SERVE_HTTPS="${TAILSCALE_SERVE_HTTPS:-true}"
USERSPACE="${TAILSCALE_USERSPACE:-false}"
SOCKET="/var/run/tailscale/tailscaled.sock"

log() {
    echo "[09_tailscale_vpn_tunnel] $*" >&2
}

mkdir -p "$STATE_DIR" /var/run/tailscale

if [ "$USERSPACE" = "true" ]; then
    tailscaled \
        --state="$STATE_DIR/tailscaled.state" \
        --socket="$SOCKET" \
        --tun=userspace-networking &
else
    tailscaled \
        --state="$STATE_DIR/tailscaled.state" \
        --socket="$SOCKET" &
fi
TAILSCALED_PID=$!

cleanup() {
    kill -TERM "$TAILSCALED_PID" 2>/dev/null || true
    wait "$TAILSCALED_PID" 2>/dev/null || true
}
trap cleanup TERM INT

# Wait for the local Tailscale daemon socket. The Compose healthcheck checks
# the same socket, so the container is healthy even while waiting for login.
waited=0
while [ ! -S "$SOCKET" ]; do
    if ! kill -0 "$TAILSCALED_PID" 2>/dev/null; then
        log "tailscaled exited before opening its socket."
        exit 1
    fi
    waited=$((waited + 1))
    if [ "$waited" -ge 60 ]; then
        log "timed out waiting for tailscaled socket."
        exit 1
    fi
    sleep 1
done

ts() {
    tailscale --socket="$SOCKET" "$@"
}

# Authenticate using TAILSCALE_AUTHKEY, or print the interactive login URL.
while true; do
    STATUS_JSON="$(ts status --json 2>/dev/null || true)"
    STATE="$(printf '%s\n' "$STATUS_JSON" | sed -n 's/.*"BackendState"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
    case "$STATE" in
        Running)
            break
            ;;
        NeedsLogin|Stopped|NoState)
            if [ -n "$AUTHKEY" ]; then
                log "Authenticating node with the configured auth key..."
                if ts up --hostname="$HOSTNAME" --authkey="$AUTHKEY" --accept-routes=false; then
                    :
                else
                    log "Authentication attempt failed; retrying in 5s."
                    sleep 5
                fi
            else
                log "Interactive login required. Open the URL printed below in a browser:"
                ts up --hostname="$HOSTNAME" --accept-routes=false || sleep 5
            fi
            ;;
        *)
            sleep 2
            ;;
    esac
done

# Expose the admin web app on the tailnet only (never Tailscale Funnel).
log "Tailscale is running; publishing admin console on the tailnet only."
while true; do
    if [ "$SERVE_HTTPS" = "true" ]; then
        if ts serve --bg --yes --https="$SERVE_PORT" "$SERVE_TARGET"; then
            break
        fi
    else
        if ts serve --bg --yes --http="$SERVE_PORT" "$SERVE_TARGET"; then
            break
        fi
    fi
    log "tailscale serve is not ready; retrying in 5s."
    sleep 5
done

log "Admin console is available only through this Tailscale tailnet node."
log "Public Funnel is not enabled."
wait "$TAILSCALED_PID"
