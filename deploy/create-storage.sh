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

echo ">> Conteneurs Blob prives \"$BLOB_CONTAINER\" (fichiers) et \"sauvegardes\" (base MySQL)"
az storage container create --name "$BLOB_CONTAINER" --connection-string "$CONN" --public-access off -o table
az storage container create --name sauvegardes --connection-string "$CONN" --public-access off -o table

echo ">> Suivi de la date de dernier acces aux fichiers (utilise par la regle de cycle de vie)"
az storage account blob-service-properties update --account-name "$SA" --resource-group "$RG" \
  --enable-last-access-tracking true -o none

echo ">> Regle de cycle de vie : fichiers non consultes depuis 30 jours -> niveau Cool ; sauvegardes supprimees apres 30 jours"
az storage account management-policy create --account-name "$SA" --resource-group "$RG" \
  --policy @deploy/lifecycle-policy.json -o none

# Ecriture dans .env (cree depuis .env.example si besoin)
[ -f .env ] || cp .env.example .env
grep -v '^AZURE_STORAGE_CONNECTION_STRING=' .env > .env.tmp || true
echo "AZURE_STORAGE_CONNECTION_STRING=$CONN" >> .env.tmp
mv .env.tmp .env
chmod 600 .env

echo
echo "Stockage pret : compte $SA, conteneurs $BLOB_CONTAINER et sauvegardes, regle de cycle de vie active"
echo "La chaine de connexion a ete ecrite dans .env (ne jamais la publier sur GitHub)."
