FROM postgres:17-alpine
COPY --chmod=755 backup.sh /usr/local/bin/learn-backup
ENTRYPOINT ["learn-backup"]
CMD ["backup"]
