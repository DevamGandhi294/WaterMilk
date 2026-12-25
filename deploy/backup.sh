#!/bin/sh
set -u
umask 077
sleep 60 # lets the api create its tables first
while true; do
  file="/backups/droply-$(date +%F).dump"
  if pg_dump -h db -U droply -Fc -f "$file.part" droply; then
    mv "$file.part" "$file"
    find /backups -name 'droply-*.dump' -mtime +13 -delete
    echo "saved $file"
    sleep 86400
  else
    echo "backup failed, trying again in 10 minutes" >&2
    sleep 600
  fi
done
