#!/usr/bin/env bash
# Parametres communs aux scripts de deploiement (modifiables)
RG="${RG:-rg-eniad-cloud-docs}"
LOCATION="${LOCATION:-francecentral}"   # si refuse par Azure for Students : westeurope, northeurope, swedencentral, uksouth
VM="${VM:-vm-eniad-docs}"
VM_SIZE="${VM_SIZE:-Standard_B1s}"      # 1 vCPU / 1 Go RAM
BLOB_CONTAINER="${BLOB_CONTAINER:-documents}"
