#!/usr/bin/env bash
# Restaure la base MySQL depuis une sauvegarde stockee dans Azure Blob Storage.
#   sudo bash deploy/restore.sh            liste les sauvegardes puis restaure la plus recente
#   sudo bash deploy/restore.sh <nom>      restaure une sauvegarde precise (ex. mysql/clouddocs-2026-12-13T02-30-00.sql.gz)
set -euo pipefail
cd "$(dirname "$0")/.."

docker compose exec -T app node scripts/sauvegarde.js lister
echo
read -r -p "La base actuelle sera remplacée. Continuer ? (oui/non) " rep
[ "$rep" = "oui" ] || { echo "Annulé."; exit 0; }

docker compose exec -T app node scripts/sauvegarde.js recuperer ${1:+"$1"} \
  | gunzip \
  | docker compose exec -T db sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$MYSQL_DATABASE" 2>/dev/null'
echo "Restauration terminée."
