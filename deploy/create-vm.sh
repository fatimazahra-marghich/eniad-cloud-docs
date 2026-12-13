#!/usr/bin/env bash
# Etape 2 - Cree la machine virtuelle Ubuntu (IaaS) et ouvre le port 80
# A lancer dans Azure Cloud Shell (Bash), depuis le dossier du projet, APRES create-storage.sh
set -euo pipefail
cd "$(dirname "$0")/.."
source deploy/config.sh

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
  --custom-data deploy/cloud-init.yaml \
  -o table

echo ">> Ouverture du port 80 (HTTP) dans le groupe de securite reseau (NSG)"
az vm open-port --resource-group "$RG" --name "$VM" --port 80 --priority 1010 -o none

IP=$(az vm show -d -g "$RG" -n "$VM" --query publicIps -o tsv)
echo
echo "VM prete. IP publique : $IP"
echo "Etape suivante :  scp -r ~/$(basename "$PWD") azureuser@$IP:~   puis   ssh azureuser@$IP"
