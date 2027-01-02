# Odoo Docker Quickstart

[![tests](https://github.com/Junmodeste/odoo-docker-quickstart/actions/workflows/tests.yml/badge.svg)](https://github.com/Junmodeste/odoo-docker-quickstart/actions/workflows/tests.yml)
[![Odoo 17 | 18 | 19 | 20](https://img.shields.io/badge/Odoo-17.0%20%7C%2018.0%20%7C%2019.0%20%7C%2020.0-714B67)](https://www.odoo.com)
[![License: LGPL-3](https://img.shields.io/badge/License-LGPL--3-blue.svg)](LICENSE)

🇫🇷 [Français](#français) · 🇬🇧 [English](#english)

## Français

Un `docker-compose.yml` prêt à l'emploi pour lancer Odoo 17, 18, 19 ou 20 et PostgreSQL 16 en une commande, avec volumes persistants.
Déposez vos modules dans `addons/`, réglez Odoo dans `config/odoo.conf` et pilotez la stack avec le `Makefile`.

### Prérequis

- Docker avec Docker Compose v2 (`docker compose`)
- `make` (facultatif : chaque cible du Makefile est une simple commande `docker compose`)

### Installation

1. `git clone https://github.com/Junmodeste/odoo-docker-quickstart.git && cd odoo-docker-quickstart`
2. `cp .env.example .env` puis changez `POSTGRES_PASSWORD` (et `ODOO_VERSION` si besoin : 17, 18, 19 ou 20).
3. `make up` (ou `docker compose up -d`) et ouvrez http://localhost:8069.

### Commandes

| Commande | Effet |
|---|---|
| `make up` | Démarre Odoo et PostgreSQL en arrière-plan |
| `make down` | Arrête les conteneurs (données conservées dans les volumes) |
| `make logs` | Suit les logs d'Odoo |
| `make shell DB=odoo` | Shell Python Odoo sur la base `odoo` |
| `make update-module MODULE=mon_module DB=odoo` | Met à jour un module |
| `make backup DB=odoo` | Sauvegarde la base et son filestore dans `backups/odoo-<date>.zip` (autre dossier : `BACKUP_DIR=…`) |
| `make restore FILE=backups/odoo-….zip DB=odoo_restauree` | Restaure une sauvegarde dans une nouvelle base ; refuse d'écraser une base existante |
| `make copy DB=odoo TO=odoo_test` | Copie une base (filestore compris) vers une base de test neutralisée |
| `make i18n-export MODULE=mon_module DB=odoo` | Écrit le modèle de traduction `addons/mon_module/i18n/mon_module.pot` (module installé sur la base) |
| `make help` | Liste toutes les commandes |
| `make test MODULE=mon_module DB=test` | Installe ou met à jour un module et lance ses tests (`--test-tags=/mon_module`) ; utilisez une base de test |
| `make test-fresh MODULE=mon_module` | Lance les tests du module sur une base neuve `test_mon_module` (créée par Odoo, supprimée avec son filestore si les tests passent, gardée pour analyse sinon) ; autre nom : `TEST_DB=…` |

### Sauvegardes

`make backup` utilise la commande `odoo db dump` de l'image officielle, sans arrêter Odoo. Le zip a le même format que celui du gestionnaire de bases d'Odoo. Il contient toutes vos données, y compris les mots de passe chiffrés des utilisateurs : `backups/` est ignoré par git, gardez-le hors de tout partage public. Un fichier `.part` est une sauvegarde interrompue, la suivante le remplace.

Sans `make` (sous Windows, n'utilisez pas `>` dans PowerShell, qui abîme les fichiers binaires). La dernière ligne efface la copie restée dans le conteneur :

```bash
docker compose exec odoo odoo db dump odoo /tmp/odoo.zip
docker compose cp odoo:/tmp/odoo.zip odoo.zip
docker compose exec odoo rm /tmp/odoo.zip
```

`make restore` charge le zip dans une base **nouvelle** : une base qui existe déjà n'est jamais écrasée. La base restaurée est active : ses serveurs de mail et ses tâches planifiées repartent aussitôt. La sauvegarde doit venir de la même version d'Odoo. La copie du zip envoyée dans le conteneur est effacée à la fin, même si la restauration échoue.

Pour essayer une mise à jour sans risque, `make copy` crée une copie **neutralisée** : Odoo y désactive les serveurs de mail et la plupart des tâches planifiées. Vos modules doivent fournir leur propre `data/neutralize.sql` s'ils appellent un service externe. La copie coupe un instant les connexions à la base d'origine : évitez les heures de travail.

**Sauvegarde planifiée** (serveur Linux) : une ligne de `crontab -e` suffit, ici chaque nuit à 2 h. Copiez aussi ces fichiers sur une autre machine : une sauvegarde qui reste sur le serveur disparaît avec lui. Pensez à faire le ménage dans les anciennes.

```
0 2 * * * cd /opt/odoo-docker-quickstart && make backup DB=odoo
```

**Changer de serveur** : `make backup` sur l'ancien, installez ce repo sur le nouveau avec la même `ODOO_VERSION` et les mêmes modules dans `addons/`, copiez le zip, puis `make up` et `make restore FILE=odoo-….zip DB=odoo`. Arrêtez l'ancien serveur avant de restaurer, sinon les deux envoient les mêmes mails.

### Mails de test (facultatif)

`docker-compose.mail.yml` ajoute [Mailpit](https://mailpit.axllent.org) : Odoo lui envoie ses mails, vous les lisez sur http://localhost:8025 et rien ne part vers de vrais destinataires.

```bash
docker compose -f docker-compose.yml -f docker-compose.mail.yml up -d
```

**Attention** : Odoo n'utilise Mailpit que si la base n'a aucun serveur de mail sortant actif. Une base restaurée avec `make restore` garde les siens et envoie donc de vrais mails : désactivez-les d'abord. Dans une copie faite avec `make copy`, les mails sont bloqués ; pour les voir dans Mailpit, archivez le serveur « neutralization - disable emails ».

### Mise en ligne en HTTPS (facultatif)

`docker-compose.https.yml` place Odoo derrière [Caddy](https://caddyserver.com), qui obtient et renouvelle seul le certificat Let's Encrypt.

1. Faites pointer votre domaine vers le serveur et ouvrez les ports 80 et 443.
2. Changez `POSTGRES_PASSWORD` dans `.env` avant le premier démarrage, et `admin_passwd` dans `config/odoo.conf`.
3. Dans `.env`, décommentez `DOMAIN`, `ODOO_DB` (le nom de la base) et la ligne `COMPOSE_FILE` de `docker-compose.https.yml`, puis `make up`.
4. Préparez la base sur votre poste, avec un mot de passe administrateur solide, puis chargez-la sur le serveur : `make backup` d'un côté, `make restore FILE=… DB=odoo` de l'autre. Le gestionnaire de bases n'est ainsi jamais exposé.

Ce que la surcharge change : le port 8069 n'est plus publié, le gestionnaire de bases est fermé, seule la base `ODOO_DB` est servie, et Odoo tourne avec deux workers et un port séparé pour les notifications en direct (`/websocket`). Les commandes `make` continuent de fonctionner.

### Module d'exemple

`addons/quickstart_example/` est un module minimal (un modèle, un champ calculé, des droits d'accès, trois tests) qui s'installe tel quel sur Odoo 17, 18 et 19 : la version du manifeste (`1.0.0`) ne porte pas de préfixe, Odoo y ajoute la sienne. Copiez-le comme point de départ ou supprimez-le. La CI l'installe et le teste sur les quatre versions avec `make test`, `make update-module` puis `make test-fresh`.

**Odoo 20** remplace `ir.model.access` et `ir.rule` par un modèle unique, `ir.access` : un fichier `ir.model.access.csv` y bloque l'installation (`KeyError: 'ir.model.access'`). Le module fournit les deux fichiers ; sur Odoo 20, remplacez dans `__manifest__.py` la ligne `"security/ir.model.access.csv"` par `"security/ir.access.csv"` (colonnes `id,name,model_id:id,group_id:id,operation,domain`, `operation` = `crud` ou une partie, ex. `r`). C'est ce que fait la CI pour la version 20.

```bash
make up
make test-fresh MODULE=quickstart_example
```

Odoo crée lui-même une base absente passée avec `-d` : `make test` fonctionne aussi sur une base qui n'existe pas encore.

### Dépendances Python (image personnalisée, facultatif)

Si vos modules ont besoin de paquets Python absents de l'image officielle (`external_dependencies` du manifeste), listez-les dans `requirements.txt` puis activez l'image personnalisée : `Dockerfile` part de `odoo:<ODOO_VERSION>` et installe ces paquets, `docker-compose.build.yml` remplace l'image du service `odoo`.

```bash
echo "humanize==4.9.0" >> requirements.txt
docker compose -f docker-compose.yml -f docker-compose.build.yml up -d
```

Pour que `make` et `docker compose` l'utilisent toujours, décommentez la ligne `COMPOSE_FILE=…` de votre système dans `.env`. L'image est reconstruite à chaque `up` (`pull_policy: build`, cache Docker), donc une modification de `requirements.txt` est prise en compte sans autre commande. Sur Odoo 18, 19 et 20 (Ubuntu 24.04), l'installation passe outre la protection PEP 668 du Python système : n'épinglez pas à d'autres versions les paquets déjà fournis par l'image (`lxml`, `psycopg2`…). La CI construit cette image et importe un paquet ajouté sur les quatre versions.

### Structure

```
addons/                   vos modules (monté sur /mnt/extra-addons), dont quickstart_example
config/odoo.conf          configuration Odoo (montée sur /etc/odoo)
.env.example              identifiants PostgreSQL et port à copier vers .env
Dockerfile                image personnalisée facultative (odoo:<version> + requirements.txt)
docker-compose.build.yml  surcharge qui active cette image
docker-compose.mail.yml   surcharge facultative : mails de test dans Mailpit
docker-compose.https.yml  surcharge facultative : mise en ligne en HTTPS (config/Caddyfile)
requirements.txt          paquets Python de vos modules (image personnalisée seulement)
```

Volumes : `db-data` (base PostgreSQL) et `odoo-data` (filestore, sessions). `docker compose down -v` les supprime.

Avant toute mise en ligne, définissez `admin_passwd` dans `config/odoo.conf` et placez Odoo derrière un proxy HTTPS (voir « Mise en ligne en HTTPS »).

### Versions supportées

Odoo **17.0**, **18.0**, **19.0** et **20.0** (images officielles `odoo:17`, `odoo:18`, `odoo:19`, `odoo:20`) avec PostgreSQL 16. Choisissez la version avec `ODOO_VERSION` dans `.env` (19 par défaut).

Une base créée avec une version ne s'ouvre pas avec une autre. Pour changer de version sans perdre vos données, lancez la nouvelle version dans un projet séparé (volumes distincts) : `COMPOSE_PROJECT_NAME=odoo17 ODOO_VERSION=17 docker compose up -d`.

Odoo 20 écoute par défaut sur `127.0.0.1` (0.0.0.0 jusqu'en 19) : sans la ligne `http_interface = 0.0.0.0` de `config/odoo.conf`, le port publié par Docker renvoie une réponse vide. Gardez-la si vous remplacez ce fichier.

### Licence

[LGPL-3](LICENSE)

### Auteur

Modeste Junior Koffi — [@Junmodeste](https://github.com/Junmodeste)

## English

A ready-to-use `docker-compose.yml` that starts Odoo 17, 18, 19 or 20 and PostgreSQL 16 with one command, with persistent volumes.
Put your modules in `addons/`, tune Odoo in `config/odoo.conf` and drive the stack with the `Makefile`.

### Requirements

- Docker with Docker Compose v2 (`docker compose`)
- `make` (optional: every Makefile target is a plain `docker compose` command)

### Installation

1. `git clone https://github.com/Junmodeste/odoo-docker-quickstart.git && cd odoo-docker-quickstart`
2. `cp .env.example .env` and change `POSTGRES_PASSWORD` (and `ODOO_VERSION` if needed: 17, 18, 19 or 20).
3. `make up` (or `docker compose up -d`) and open http://localhost:8069.

### Commands

| Command | Effect |
|---|---|
| `make up` | Start Odoo and PostgreSQL in the background |
| `make down` | Stop the containers (data kept in volumes) |
| `make logs` | Follow Odoo logs |
| `make shell DB=odoo` | Odoo Python shell on database `odoo` |
| `make update-module MODULE=my_module DB=odoo` | Update a module |
| `make backup DB=odoo` | Back up the database and its filestore to `backups/odoo-<date>.zip` (other folder: `BACKUP_DIR=…`) |
| `make restore FILE=backups/odoo-….zip DB=odoo_restored` | Restore a backup into a new database; refuses to overwrite an existing one |
| `make copy DB=odoo TO=odoo_test` | Copy a database (filestore included) to a neutralized test database |
| `make i18n-export MODULE=my_module DB=odoo` | Write the translation template `addons/my_module/i18n/my_module.pot` (module installed on the database) |
| `make help` | List all the commands (in French) |
| `make test MODULE=my_module DB=test` | Install or update a module and run its tests (`--test-tags=/my_module`); use a test database |
| `make test-fresh MODULE=my_module` | Run the module's tests on a brand-new `test_my_module` database (created by Odoo, dropped with its filestore when the tests pass, kept for inspection otherwise); other name: `TEST_DB=…` |

### Backups

`make backup` uses the `odoo db dump` command of the official image, without stopping Odoo. The zip has the same format as the one from Odoo's database manager. It holds all your data, including the users' hashed passwords: `backups/` is ignored by git, keep it out of any public share. A `.part` file is an interrupted backup, the next one replaces it.

Without `make` (on Windows, do not use `>` in PowerShell, it corrupts binary files). The last line deletes the copy left in the container:

```bash
docker compose exec odoo odoo db dump odoo /tmp/odoo.zip
docker compose cp odoo:/tmp/odoo.zip odoo.zip
docker compose exec odoo rm /tmp/odoo.zip
```

`make restore` loads the zip into a **new** database: an existing one is never overwritten. The restored database is live: its mail servers and scheduled actions start again at once. The backup must come from the same Odoo version. The copy of the zip sent to the container is deleted at the end, even if the restore fails.

To try an update safely, `make copy` creates a **neutralized** copy: Odoo disables its mail servers and most scheduled actions. Your modules must ship their own `data/neutralize.sql` if they call an external service. The copy briefly cuts the connections to the source database: avoid working hours.

**Scheduled backup** (Linux server): one `crontab -e` line is enough, here every night at 2 am. Copy these files to another machine too: a backup kept on the server is lost with it. Remember to clean up the old ones.

```
0 2 * * * cd /opt/odoo-docker-quickstart && make backup DB=odoo
```

**Moving to another server**: `make backup` on the old one, install this repo on the new one with the same `ODOO_VERSION` and the same modules in `addons/`, copy the zip, then `make up` and `make restore FILE=odoo-….zip DB=odoo`. Stop the old server before restoring, otherwise both send the same emails.

### Test emails (optional)

`docker-compose.mail.yml` adds [Mailpit](https://mailpit.axllent.org): Odoo sends it its emails, you read them on http://localhost:8025 and nothing reaches real recipients.

```bash
docker compose -f docker-compose.yml -f docker-compose.mail.yml up -d
```

**Warning**: Odoo uses Mailpit only when the database has no active outgoing mail server. A database restored with `make restore` keeps its own and therefore sends real emails: disable them first. In a copy made with `make copy`, emails are blocked; to see them in Mailpit, archive the "neutralization - disable emails" server.

### Going live over HTTPS (optional)

`docker-compose.https.yml` puts Odoo behind [Caddy](https://caddyserver.com), which gets and renews the Let's Encrypt certificate by itself.

1. Point your domain to the server and open ports 80 and 443.
2. Change `POSTGRES_PASSWORD` in `.env` before the first start, and `admin_passwd` in `config/odoo.conf`.
3. In `.env`, uncomment `DOMAIN`, `ODOO_DB` (the database name) and the `COMPOSE_FILE` line of `docker-compose.https.yml`, then `make up`.
4. Prepare the database on your own machine, with a strong administrator password, then load it on the server: `make backup` on one side, `make restore FILE=… DB=odoo` on the other. The database manager is never exposed this way.

What the override changes: port 8069 is no longer published, the database manager is closed, only the `ODOO_DB` database is served, and Odoo runs with two workers and a separate port for live notifications (`/websocket`). The `make` commands keep working.

### Example module

`addons/quickstart_example/` is a minimal module (one model, one computed field, access rights, three tests) that installs as is on Odoo 17, 18 and 19: its manifest version (`1.0.0`) has no series prefix, so Odoo prepends its own. Copy it as a starting point or delete it. CI installs and tests it on all four versions with `make test`, `make update-module` then `make test-fresh`.

**Odoo 20** replaces `ir.model.access` and `ir.rule` with a single model, `ir.access`: an `ir.model.access.csv` file breaks the install there (`KeyError: 'ir.model.access'`). The module ships both files; on Odoo 20, replace the `"security/ir.model.access.csv"` line of `__manifest__.py` with `"security/ir.access.csv"` (columns `id,name,model_id:id,group_id:id,operation,domain`, `operation` = `crud` or a subset such as `r`). CI does exactly that for version 20.

```bash
make up
make test-fresh MODULE=quickstart_example
```

Odoo creates a missing database passed with `-d` by itself: `make test` also works on a database that does not exist yet.

### Python dependencies (custom image, optional)

If your modules need Python packages missing from the official image (manifest `external_dependencies`), list them in `requirements.txt` and enable the custom image: `Dockerfile` starts from `odoo:<ODOO_VERSION>` and installs them, `docker-compose.build.yml` swaps the image of the `odoo` service.

```bash
echo "humanize==4.9.0" >> requirements.txt
docker compose -f docker-compose.yml -f docker-compose.build.yml up -d
```

To make `make` and `docker compose` always use it, uncomment the `COMPOSE_FILE=…` line for your OS in `.env`. The image is rebuilt on every `up` (`pull_policy: build`, Docker cache), so a change to `requirements.txt` is picked up with no extra command. On Odoo 18, 19 and 20 (Ubuntu 24.04) the install overrides the PEP 668 protection of the system Python: do not pin packages already shipped by the image (`lxml`, `psycopg2`…) to other versions. CI builds this image and imports an added package on all four versions.

Volumes: `db-data` (PostgreSQL) and `odoo-data` (filestore, sessions). `docker compose down -v` deletes them.

Before going live, set `admin_passwd` in `config/odoo.conf` and put Odoo behind an HTTPS proxy (see "Going live over HTTPS").

### Supported versions

Odoo **17.0**, **18.0**, **19.0** and **20.0** (official `odoo:17`, `odoo:18`, `odoo:19`, `odoo:20` images) with PostgreSQL 16. Pick the version with `ODOO_VERSION` in `.env` (19 by default).

A database created with one version does not open with another. To switch versions without losing data, run the new version as a separate project (separate volumes): `COMPOSE_PROJECT_NAME=odoo17 ODOO_VERSION=17 docker compose up -d`.

Odoo 20 listens on `127.0.0.1` by default (0.0.0.0 up to 19): without the `http_interface = 0.0.0.0` line of `config/odoo.conf`, the port published by Docker returns an empty reply. Keep it if you replace that file.

### License

[LGPL-3](LICENSE)

### Author

Modeste Junior Koffi — [@Junmodeste](https://github.com/Junmodeste)
