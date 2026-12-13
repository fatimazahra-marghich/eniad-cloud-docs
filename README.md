# Cartable — ENIAD Cloud Docs

**Plateforme de partage de documents de cours déployée sur Microsoft Azure (VM Linux + Azure Blob Storage)**

*Cartable* est le nom de l'application vue par les étudiants ; *ENIAD Cloud Docs* est le nom du projet.

Mini-Projet 2 — Module *Cloud Computing & Virtualisation* — ENIAD Berkane, 5ᵉ année Génie Informatique (2026-2027)

**Réalisé par :** Fatima Zahra Marghich & Fatima Zahra Guitouni (GI2F)

---

## 1. Contexte

À l'école, les supports de cours, énoncés de TP et comptes rendus circulent surtout par des groupes WhatsApp, des clés USB ou des emails. Les fichiers se perdent dans les conversations, ne sont pas classés par module et ne sont plus disponibles quand un téléphone change ou qu'un lien expire.

Le cloud public permet aujourd'hui de déployer une application accessible partout, sans acheter de serveur, en payant uniquement les ressources utilisées.

## 2. Problématique

> Comment mettre à disposition des étudiants une plateforme centralisée, accessible depuis Internet et fiable, pour partager les documents de cours, en s'appuyant sur les services d'un cloud public plutôt que sur une infrastructure physique ?

Cela soulève plusieurs questions techniques :
- Où **héberger l'application** (calcul) et comment la rendre accessible depuis Internet ?
- Où **stocker les fichiers** de façon durable et extensible, sans saturer le disque d'un serveur ?
- Comment **sécuriser** l'accès (ports exposés, fichiers non publics, secrets) ?
- Comment rendre le déploiement **reproductible** ?

## 3. Objectifs

1. Apprendre à utiliser un **cloud public** (Microsoft Azure) pour déployer une application web.
2. Créer et configurer une **machine virtuelle Linux** (IaaS) : taille, image, réseau virtuel, IP publique, groupe de sécurité réseau.
3. Utiliser un **service de stockage cloud** managé : **Azure Blob Storage**.
4. **Conteneuriser** l'application avec **Docker** et **Docker Compose**.
5. Mettre un **serveur web Nginx** en reverse proxy et une **base de données MySQL**.
6. Automatiser la création de l'infrastructure avec **Azure CLI**.

## 4. Solution proposée

Une application web qui permet de **déposer, rechercher, télécharger et supprimer** des documents classés par module.

- Les **fichiers** sont envoyés dans un **conteneur Azure Blob Storage privé**.
- Les **métadonnées** (titre, module, auteur, taille, nombre de téléchargements…) sont enregistrées dans **MySQL**.
- Le **téléchargement** se fait par un **lien SAS** (Shared Access Signature) temporaire : lecture seule, valable 10 minutes. Le conteneur n'est jamais public.
- L'application tourne dans des **conteneurs Docker** sur une **VM Ubuntu Azure**. **Nginx** est le seul service exposé sur Internet, en **HTTPS** (certificat Let's Encrypt sur le nom DNS Azure de la VM).
- La base MySQL est **sauvegardée chaque nuit** dans un second conteneur Blob, `sauvegardes`.
- Une **règle de cycle de vie** du compte de stockage passe au niveau *Cool* (moins cher) les fichiers non consultés depuis 30 jours, et supprime les sauvegardes de plus de 30 jours.

### Architecture

```
                       Utilisateur (navigateur, PC ou téléphone)
                                       │  HTTPS :443  (HTTP :80 redirigé)
                                       ▼
┌──────────────────────────── Microsoft Azure (groupe rg-eniad-cloud-docs) ───────────────────────────┐
│                                                                                                      │
│   NSG (pare-feu) : ports 22 (SSH), 80 (HTTP) et 443 (HTTPS) uniquement                               │
│   ┌───────────────── VM Ubuntu 22.04 – Standard_B1s – IP publique ─────────────────┐                 │
│   │  Docker Compose — réseau interne "backend"                                     │                 │
│   │   ┌─────────┐      ┌────────────────────┐      ┌───────────┐                   │                 │
│   │   │  Nginx  │ ───▶ │  App Node.js 20    │ ───▶ │ MySQL 8.0 │  (métadonnées)     │                 │
│   │   │ :80/443 │      │  Express  :3000    │      │  :3306    │  volume db_data    │                 │
│   │   └─────────┘      └─────────┬──────────┘      └───────────┘                   │                 │
│   └──────────────────────────────┼──────────────────────────────────────────────────┘                 │
│                                  │ SDK @azure/storage-blob (HTTPS)                                    │
│                                  ▼                                                                    │
│     Compte de stockage StorageV2 (LRS) ── conteneur privé "documents"   (fichiers)                    │
│                                         └─ conteneur privé "sauvegardes" (base MySQL, chaque nuit)     │
│     Règle de cycle de vie : fichiers non consultés 30 j → Cool ; sauvegardes supprimées après 30 j     │
└──────────────────────────────────────────────────────────────────────────────────────────────────────┘
        Téléchargement : l'app génère un lien SAS (lecture, 10 min) → le navigateur lit directement le Blob
```

### Technologies

| Couche | Technologie | Rôle |
|---|---|---|
| Cloud public | Microsoft Azure (abonnement *Azure for Students*) | Hébergement |
| Calcul (IaaS) | VM Ubuntu Server 22.04 LTS, Standard_B1s | Exécute les conteneurs |
| Réseau | VNet, IP publique avec nom DNS Azure, NSG | Accès Internet filtré |
| Stockage cloud | Azure Blob Storage (StorageV2, LRS, TLS 1.2, accès public désactivé, règle de cycle de vie) | Fichiers et sauvegardes de la base |
| Conteneurs | Docker, Docker Compose | Isolation et déploiement reproductible |
| Serveur web | Nginx, certificat Let's Encrypt (Certbot) | Reverse proxy HTTPS, limite de taille d'envoi, en-têtes de sécurité |
| Application | Node.js 20, Express, Multer, bcryptjs, SDK `@azure/storage-blob` | API REST, comptes et interface web |
| Base de données | MySQL 8.0 | Comptes, sessions et métadonnées des documents |
| Automatisation | Azure CLI, cloud-init, cron | Création de l'infrastructure, installation de Docker, sauvegardes et renouvellement du certificat |

### Fonctionnalités

- **Comptes** : inscription, connexion et déconnexion. Il faut être connecté pour consulter, déposer ou télécharger.
- **Droits** : seul l'auteur d'un document peut le supprimer ; un administrateur (emails listés dans `ADMIN_EMAILS`) peut tout supprimer.
- **Mes documents** : filtre qui affiche uniquement ses propres dépôts.
- Dépôt d'un document depuis un panneau latéral (glisser-déposer, titre proposé à partir du nom du fichier) : PDF, Word, PowerPoint, Excel, TXT, ZIP, images — 20 Mo maximum.
- Liste des documents avec recherche (titre, auteur, nom de fichier), filtre par module et tri (récents, plus téléchargés, titre).
- Téléchargement par lien SAS temporaire, avec compteur de téléchargements.
- Suppression (fichier dans Blob + ligne dans la base).
- Nombre de documents et volume affichés pour chaque module.
- Indicateur d'état en bas de page : nom de la VM, état de MySQL et d'Azure Blob (détail complet sur `/api/health`).
- Interface adaptée au téléphone, polices hébergées par l'application (aucune dépendance à un site externe).
- **Exploitation** : HTTPS automatique, sauvegarde nocturne de la base dans Azure Blob avec script de restauration, optimisation des coûts du stockage.

---

## 5. Structure du dépôt

```
├── app/
│   ├── server.js            # API REST Express (upload, liste, SAS, suppression)
│   ├── public/index.html    # interface web
│   ├── public/fonts/        # polices Bricolage Grotesque et Figtree (licence OFL)
│   ├── scripts/sauvegarde.js # envoi / liste / récupération des sauvegardes dans Azure Blob
│   ├── package.json
│   └── Dockerfile
├── db/init.sql              # tables utilisateurs, sessions et documents
├── nginx/
│   ├── conf.d/http.conf     # serveur HTTP (remplacé par une redirection une fois le HTTPS activé)
│   ├── snippets/app.conf    # réglages communs : proxy vers l'application, en-têtes de sécurité
│   └── modeles/             # modèles HTTPS utilisés par deploy/enable-https.sh
├── docker-compose.yml       # déploiement sur Azure (Nginx + App + MySQL)
├── docker-compose.local.yml # exécution locale avec l'émulateur Azurite
├── .env.example             # modèle des variables (copier en .env)
└── deploy/
    ├── config.sh            # paramètres (région, noms, taille de VM)
    ├── create-storage.sh    # 1. groupe de ressources + stockage + conteneurs + règle de cycle de vie
    ├── lifecycle-policy.json#    règle de cycle de vie du stockage
    ├── create-vm.sh         # 2. VM Ubuntu avec nom DNS + ouverture des ports 80 et 443
    ├── cloud-init.yaml      #    installe Docker au premier démarrage de la VM
    ├── deploy-app.sh        # 3. lance l'application et programme la sauvegarde nocturne
    ├── enable-https.sh      # 4. certificat Let's Encrypt et passage en HTTPS
    ├── backup.sh            #    sauvegarde de la base vers Azure Blob (lancée par cron)
    ├── restore.sh           #    restauration de la base depuis une sauvegarde
    └── cleanup.sh           # supprime toutes les ressources Azure
```

---

## 6. Installation et exécution

### 6.1 Déploiement sur Microsoft Azure

**Prérequis :** un abonnement Azure (par exemple *Azure for Students*, gratuit avec l'email de l'école). Rien à installer sur le PC : tout se fait dans **Azure Cloud Shell** (Bash), depuis le navigateur.

**1. Ouvrir Cloud Shell et récupérer le projet**

Portail Azure → icône `>_` → **Bash**, puis :
```bash
git clone https://github.com/fatimazahra-marghich/eniad-cloud-docs.git
cd eniad-cloud-docs
```

**2. Créer le stockage cloud (Blob)**
```bash
bash deploy/create-storage.sh
```
Le script crée le groupe de ressources, un compte de stockage au nom unique, les conteneurs privés `documents` et `sauvegardes`, active le suivi de la date de dernier accès et applique la règle de cycle de vie (`deploy/lifecycle-policy.json`). Il écrit aussi la chaîne de connexion dans `.env`.

> Si Azure refuse la région (`RequestDisallowedByAzure`), utilisez-en une autre :
> `LOCATION=westeurope bash deploy/create-storage.sh`, puis gardez **la même région** pour l'étape 3.

**3. Créer la machine virtuelle**
```bash
bash deploy/create-vm.sh        # ou : LOCATION=westeurope bash deploy/create-vm.sh
```
Notez l'**IP publique** et le **nom DNS** (`cartable-xxxxxx.<région>.cloudapp.azure.com`) affichés à la fin.

**4. Copier le projet sur la VM et s'y connecter**
```bash
IP=$(az vm show -d -g rg-eniad-cloud-docs -n vm-eniad-docs --query publicIps -o tsv)
scp -r ~/eniad-cloud-docs azureuser@$IP:~
ssh azureuser@$IP
```

**5. Lancer l'application (sur la VM)**
```bash
cd eniad-cloud-docs
nano .env                        # changer DB_PASSWORD et MYSQL_ROOT_PASSWORD, renseigner ADMIN_EMAILS
                                 # (et ALLOWED_EMAIL_DOMAIN pour n'accepter que les emails de l'école)
bash deploy/deploy-app.sh
```
Le premier lancement prend 5 à 10 minutes (téléchargement des images, construction). Le script programme aussi la sauvegarde nocturne de la base (02h30).

**6. Activer le HTTPS (sur la VM)**
```bash
sudo bash deploy/enable-https.sh <nom-DNS> <votre-email>
```
Le script obtient un certificat gratuit Let's Encrypt, passe Nginx en HTTPS (HTTP redirige vers HTTPS) et programme le renouvellement automatique du certificat.

**7. Ouvrir l'application :** `https://<nom-DNS>`, puis **Créer un compte**. Un compte créé avec un email listé dans `ADMIN_EMAILS` reçoit le rôle administrateur.

**Commandes utiles (sur la VM)**
```bash
sudo docker compose ps                 # état des conteneurs
sudo docker compose logs -f app        # logs de l'application
sudo docker compose restart            # redémarrer
curl -k https://localhost/api/health   # état VM / MySQL / Azure Blob
sudo bash deploy/backup.sh             # sauvegarde immédiate de la base
sudo docker compose exec app node scripts/sauvegarde.js lister   # sauvegardes disponibles
sudo bash deploy/restore.sh            # restaurer la sauvegarde la plus récente
```

**Économiser les crédits / tout supprimer (depuis Cloud Shell)**
```bash
az vm deallocate -g rg-eniad-cloud-docs -n vm-eniad-docs   # arrêter la VM
az vm start      -g rg-eniad-cloud-docs -n vm-eniad-docs   # la redémarrer
bash deploy/cleanup.sh                                       # supprimer toutes les ressources
```

### 6.2 Exécution locale (sans compte Azure)

**Prérequis :** Docker et Docker Compose. L'émulateur officiel **Azurite** remplace Azure Blob Storage.
```bash
cp .env.example .env
docker compose -f docker-compose.yml -f docker-compose.local.yml up -d --build
```
Ouvrir http://localhost

Pour arrêter : `docker compose -f docker-compose.yml -f docker-compose.local.yml down`

---

## 7. API REST

| Méthode | Route | Description |
|---|---|---|
| GET | `/api/health` | État de la VM, de MySQL et d'Azure Blob |
| POST | `/api/auth/inscription` | Création de compte `{nom, email, mot_de_passe}` |
| POST | `/api/auth/connexion` | Connexion `{email, mot_de_passe}`, pose le cookie de session |
| POST | `/api/auth/deconnexion` | Fin de la session |
| GET | `/api/me` | Utilisateur connecté (ou `null`) |
| GET | `/api/modules` | Modules, nombre de documents par module et nombre de « mes documents » |
| GET | `/api/documents?q=&module=&mine=1` | Liste, recherche et filtres (connexion obligatoire) |
| POST | `/api/documents` | Envoi (`multipart/form-data` : `fichier`, `titre`, `module`, `description`) |
| GET | `/api/documents/:id/download` | Redirection vers un lien SAS temporaire |
| DELETE | `/api/documents/:id` | Suppression (Blob + base), réservée à l'auteur ou à un administrateur |

## 8. Sécurité

- **Mots de passe** hachés avec **bcrypt** (jamais stockés en clair), 8 caractères minimum.
- **Sessions** : jeton aléatoire de 256 bits dans un cookie `HttpOnly` et `SameSite=Lax` ; seule son empreinte SHA-256 est stockée en base ; expiration après 7 jours.
- **Anti force brute** : après 10 échecs de connexion, l'adresse IP est bloquée 15 minutes.
- **Contrôle d'accès** : toutes les routes de documents exigent une session ; la suppression est vérifiée côté serveur (auteur ou administrateur).
- **Inscription limitée** possible au domaine email de l'école (`ALLOWED_EMAIL_DOMAIN`).
- **HTTPS** avec un certificat Let's Encrypt (TLS 1.2 et 1.3), redirection automatique de HTTP vers HTTPS, en-tête **HSTS** ; le cookie de session reçoit alors l'attribut `Secure`.
- Seul **Nginx (ports 80 et 443)** est exposé. Node.js (3000) et MySQL (3306) restent sur le réseau interne Docker, et le NSG n'ouvre que les ports 22, 80 et 443.
- Le conteneur Blob est **privé**. Les fichiers ne sont accessibles que par des **liens SAS en lecture seule qui expirent après 10 minutes**.
- Le compte de stockage impose **HTTPS** et **TLS 1.2 minimum**.
- Les secrets (mots de passe, chaîne de connexion) sont dans **`.env`**, exclu de Git (`.gitignore`).
- L'application filtre les **types de fichiers** et limite la **taille** (20 Mo). Nginx bloque aussi au-delà de 25 Mo.
- Les conteneurs Node.js tournent avec un **utilisateur non root**.
- **Sauvegarde** quotidienne de la base dans un conteneur Blob privé, conservée 30 jours ; une sauvegarde vide est refusée et supprimée.

## 9. Améliorations possibles

- Connexion unique avec les comptes Microsoft de l'école (Microsoft Entra ID) et vérification de l'email à l'inscription.
- Base de données managée (Azure Database for MySQL) à la place du conteneur MySQL.
- Pipeline CI/CD avec GitHub Actions pour redéployer automatiquement à chaque `git push`.
- Supervision avec Azure Monitor (alertes sur le CPU et la disponibilité de la VM).
