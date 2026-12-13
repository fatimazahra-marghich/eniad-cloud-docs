#!/usr/bin/env bash
# Active le HTTPS avec un certificat Let's Encrypt gratuit. A lancer SUR LA VM, dans le dossier du projet,
# une fois l'application en ligne en HTTP.
#   Usage : sudo bash deploy/enable-https.sh <nom-de-domaine> <email>
#   Exemple : sudo bash deploy/enable-https.sh cartable-ab12cd.francecentral.cloudapp.azure.com prenom.nom@exemple.ma
# Le nom de domaine est affiché à la fin de deploy/create-vm.sh (nom DNS Azure de l'IP publique).
set -euo pipefail
cd "$(dirname "$0")/.."

DOMAINE="${1:-}"
EMAIL="${2:-}"
if [ -z "$DOMAINE" ] || [ -z "$EMAIL" ]; then
  echo "Usage : sudo bash deploy/enable-https.sh <nom-de-domaine> <email>"
  exit 1
fi

echo ">> Vérification : le site répond en HTTP sur $DOMAINE"
if ! curl -sf -o /dev/null "http://$DOMAINE/api/health"; then
  echo "!! http://$DOMAINE ne répond pas. Vérifiez que l'application tourne et que le port 80 est ouvert."
  exit 1
fi

echo ">> Demande du certificat Let's Encrypt (validation par le port 80)"
docker compose run --rm certbot certonly --webroot -w /var/www/certbot \
  -d "$DOMAINE" --email "$EMAIL" --agree-tos --no-eff-email --non-interactive

echo ">> Configuration de Nginx en HTTPS"
sed "s/__DOMAINE__/$DOMAINE/g" nginx/modeles/https.conf.modele > nginx/conf.d/https.conf
cp nginx/modeles/http-redirection.conf.modele nginx/conf.d/http.conf
docker compose exec -T nginx nginx -t
docker compose exec -T nginx nginx -s reload

echo ">> Renouvellement automatique du certificat (tous les jours à 03h17, effectif avant expiration)"
cat > /etc/cron.d/cartable-certificat <<EOF
17 3 * * * root cd $PWD && docker compose run --rm certbot renew --quiet && docker compose exec -T nginx nginx -s reload >> /var/log/cartable-certificat.log 2>&1
EOF
chmod 644 /etc/cron.d/cartable-certificat

echo
echo "HTTPS actif : https://$DOMAINE (http:// redirige automatiquement vers https://)"
