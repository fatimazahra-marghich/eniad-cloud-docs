#!/usr/bin/env bash
# Etape 3 - Lance l'application. A executer SUR LA VM, dans le dossier du projet.
set -euo pipefail
cd "$(dirname "$0")/.."

echo ">> Attente de la fin de l'installation de Docker (cloud-init)"
cloud-init status --wait >/dev/null 2>&1 || true
if ! command -v docker >/dev/null; then
  echo ">> Docker absent : installation"
  curl -fsSL https://get.docker.com | sudo sh
fi

if [ ! -f .env ] || ! grep -q '^AZURE_STORAGE_CONNECTION_STRING=DefaultEndpoints' .env; then
  echo "!! .env manquant ou sans chaine de connexion Azure."
  echo "   Lancez d'abord deploy/create-storage.sh dans Cloud Shell, puis recopiez le projet sur la VM."
  exit 1
fi

# Nom de la VM affiche en bas de la page (sinon on verrait l'identifiant du conteneur)
grep -q '^SERVER_NAME=' .env || echo "SERVER_NAME=$(hostname)" >> .env

# 1 Go de RAM sur la B1s : ajout de 2 Go de swap pour MySQL et la construction de l'image
if ! swapon --show | grep -q /swapfile; then
  echo ">> Ajout d'un fichier d'echange (swap) de 2 Go"
  sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile
  sudo mkswap /swapfile >/dev/null && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi

echo ">> Construction et demarrage des conteneurs (5 a 10 min la premiere fois)"
sudo docker compose up -d --build
sudo docker compose ps

echo ">> Test de l'application"
for i in $(seq 1 30); do
  if curl -sf http://localhost/api/health; then echo; break; fi
  sleep 5
done
echo ">> Sauvegarde automatique de la base vers Azure Blob, chaque nuit a 02h30"
echo "30 2 * * * root cd $PWD && bash deploy/backup.sh >> /var/log/cartable-sauvegarde.log 2>&1" | sudo tee /etc/cron.d/cartable-sauvegarde >/dev/null
sudo chmod 644 /etc/cron.d/cartable-sauvegarde

IP=$(curl -s -H Metadata:true "http://169.254.169.254/metadata/instance/network/interface/0/ipv4/ipAddress/0/publicIpAddress?api-version=2021-02-01&format=text" || true)
echo "Application en ligne : http://${IP:-<IP-publique>}"
echo "Etape suivante (HTTPS) : sudo bash deploy/enable-https.sh <nom-DNS-affiche-par-create-vm.sh> <votre-email>"
