FROM postgres:17-alpine
COPY --chmod=755 backup.sh /usr/local/bin/academy-backup
ENTRYPOINT ["academy-backup"]
CMD ["backup"]
