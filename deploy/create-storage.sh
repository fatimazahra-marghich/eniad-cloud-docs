#!/usr/bin/env bash
# Etape 1 - Cree le stockage cloud : groupe de ressources + compte de stockage + conteneur Blob prive
# A lancer dans Azure Cloud Shell (Bash), depuis le dossier du projet.
# Ecrit automatiquement la chaine de connexion dans le fichier .env du projet.
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/config.sh

echo ">> Enregistrement des fournisseurs Azure (une seule fois par abonnement)"
for ns in Microsoft.Storage Microsoft.Compute Microsoft.Network; do
  az provider register --namespace "$ns" --wait -o none
done

echo ">> Groupe de ressources $RG ($LOCATION)"
az group create --name "$RG" --location "$LOCATION" -o table

# Le nom d'un compte de stockage doit etre unique dans tout Azure (3-24 minuscules/chiffres)
SA="steniaddocs$(tr -dc 'a-z0-9' </dev/urandom | head -c 8)"
echo ">> Compte de stockage $SA (StorageV2, LRS, HTTPS uniquement, aucun acces public)"
az storage account create \
  --name "$SA" \
  --resource-group "$RG" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --kind StorageV2 \
  --access-tier Hot \
  --https-only true \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  -o table

CONN=$(az storage account show-connection-string -g "$RG" -n "$SA" --query connectionString -o tsv)

echo ">> Conteneur Blob prive \"$BLOB_CONTAINER\""
az storage container create --name "$BLOB_CONTAINER" --connection-string "$CONN" --public-access off -o table

# Ecriture dans .env (cree depuis .env.example si besoin)
[ -f .env ] || cp .env.example .env
grep -v '^AZURE_STORAGE_CONNECTION_STRING=' .env > .env.tmp || true
echo "AZURE_STORAGE_CONNECTION_STRING=$CONN" >> .env.tmp
mv .env.tmp .env
chmod 600 .env

echo
echo "Stockage pret : compte $SA, conteneur $BLOB_CONTAINER"
echo "La chaine de connexion a ete ecrite dans .env (ne jamais la publier sur GitHub)."
