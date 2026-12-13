#!/usr/bin/env bash
# Supprime TOUTES les ressources du projet (VM, IP, disque, reseau, stockage) - apres la soutenance
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/config.sh
az group delete --name "$RG" --yes --no-wait
echo "Suppression lancee pour le groupe $RG."
