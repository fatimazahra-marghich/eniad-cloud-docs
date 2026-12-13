#!/usr/bin/env bash
# Etape 2 - Cree la machine virtuelle Ubuntu (IaaS) avec un nom DNS Azure, et ouvre les ports 80 et 443
# A lancer dans Azure Cloud Shell (Bash), depuis le dossier du projet, APRES create-storage.sh
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/config.sh

# Nom DNS gratuit fourni par Azure : <DNS_LABEL>.<region>.cloudapp.azure.com (necessaire pour le HTTPS)
DNS_LABEL="${DNS_LABEL:-cartable-$(tr -dc 'a-z0-9' </dev/urandom | head -c 6)}"

az group create --name "$RG" --location "$LOCATION" -o none

echo ">> Creation de la VM $VM ($VM_SIZE, Ubuntu 22.04 LTS) - 2 a 3 minutes"
az vm create \
  --resource-group "$RG" \
  --name "$VM" \
  --image Ubuntu2204 \
  --size "$VM_SIZE" \
  --admin-username azureuser \
  --generate-ssh-keys \
  --public-ip-sku Standard \
  --public-ip-address-dns-name "$DNS_LABEL" \
  --custom-data deploy/cloud-init.yaml \
  -o table

echo ">> Ouverture des ports 80 (HTTP) et 443 (HTTPS) dans le groupe de securite reseau (NSG)"
az vm open-port --resource-group "$RG" --name "$VM" --port 80,443 --priority 1010 -o none

IP=$(az vm show -d -g "$RG" -n "$VM" --query publicIps -o tsv)
FQDN=$(az vm show -d -g "$RG" -n "$VM" --query fqdns -o tsv)
echo
echo "VM prete."
echo "  IP publique : $IP"
echo "  Nom DNS     : $FQDN"
echo
echo "Etapes suivantes :"
echo "  scp -r ~/$(basename "$PWD") azureuser@$IP:~"
echo "  ssh azureuser@$IP"
echo "  puis sur la VM : bash deploy/deploy-app.sh"
echo "  et enfin       : sudo bash deploy/enable-https.sh $FQDN <votre-email>"
