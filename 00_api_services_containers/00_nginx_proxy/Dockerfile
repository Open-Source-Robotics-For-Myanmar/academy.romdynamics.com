FROM nginx:1.28-alpine
ENV TZ=UTC

COPY default-development.conf.template default-staging.conf.template default-production.conf.template proxy_locations.conf entrypoint.sh /opt/nginx/
RUN chmod +x /opt/nginx/entrypoint.sh

EXPOSE 80 443

ENTRYPOINT ["/opt/nginx/entrypoint.sh"]
CMD ["nginx", "-g", "daemon off;"]
