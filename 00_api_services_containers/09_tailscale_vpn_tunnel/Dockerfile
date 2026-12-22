FROM tailscale/tailscale:stable

ENV TZ=UTC

COPY entrypoint.sh /usr/local/bin/academy-tailscale-entrypoint.sh
RUN chmod +x /usr/local/bin/academy-tailscale-entrypoint.sh

ENTRYPOINT ["/usr/local/bin/academy-tailscale-entrypoint.sh"]
