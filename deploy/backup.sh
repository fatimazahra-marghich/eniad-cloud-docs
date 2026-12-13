#!/usr/bin/env bash
# Sauvegarde la base MySQL dans Azure Blob Storage (conteneur "sauvegardes").
# Lancee chaque nuit a 02h30 par cron (installe par deploy-app.sh). A la main : sudo bash deploy/backup.sh
# Les sauvegardes de plus de 30 jours sont supprimees par la regle de cycle de vie du compte de stockage.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "[$(date -Is)] Sauvegarde de la base"
docker compose exec -T db sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --no-tablespaces "$MYSQL_DATABASE" 2>/dev/null' \
  | gzip -9 \
  | docker compose exec -T app node scripts/sauvegarde.js envoyer
