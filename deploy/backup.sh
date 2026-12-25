#!/bin/sh
set -u
umask 077
sleep 60 # lets the api create its tables first
while true; do
  file="/backups/novito-$(date +%F).dump"
  if pg_dump -h db -U novito -Fc -f "$file.part" novito; then
    mv "$file.part" "$file"
    find /backups -name 'novito-*.dump' -mtime +13 -delete
    echo "saved $file"
    sleep 86400
  else
    echo "backup failed, trying again in 10 minutes" >&2
    sleep 600
  fi
done
