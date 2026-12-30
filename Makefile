# Raccourcis pour la stack Odoo (version : ODOO_VERSION dans .env). Variables : DB (base), MODULE (module à mettre à jour).
DB ?= odoo
# Port HTTP interne de `make test` : en 18/19, --test-enable démarre le serveur HTTP même avec --no-http,
# et 8069 est déjà pris par l'Odoo en cours dans le conteneur.
TEST_HTTP_PORT ?= 8169
# Base jetable de `make test-fresh` (supprimée puis recréée à chaque lancement).
TEST_DB ?= test_$(MODULE)
# Dossier des sauvegardes sur l'hôte (ignoré par git : il contient vos données).
BACKUP_DIR ?= backups
COMPOSE = docker compose
# Supprime la base TEST_DB et son filestore (clients PostgreSQL de l'image Odoo, variables PG* du compose).
DROP_TEST_DB = $(COMPOSE) exec odoo sh -c 'dropdb --if-exists --force "$$1" && rm -rf "/var/lib/odoo/filestore/$$1"' _ $(TEST_DB)

.PHONY: up down logs shell update-module test test-fresh backup restore copy i18n-export help

up: ## Démarre Odoo et PostgreSQL en arrière-plan
	$(COMPOSE) up -d

down: ## Arrête les conteneurs (les volumes sont conservés)
	$(COMPOSE) down

logs: ## Suit les logs d'Odoo
	$(COMPOSE) logs -f odoo

shell: ## Ouvre un shell Python Odoo sur la base DB
	$(COMPOSE) exec odoo odoo shell -d $(DB) --no-http

update-module: ## Met à jour MODULE sur la base DB : make update-module MODULE=mon_module DB=odoo
	@test -n "$(MODULE)" || (echo "Usage : make update-module MODULE=mon_module [DB=odoo]" && exit 1)
	$(COMPOSE) exec odoo odoo -d $(DB) -u $(MODULE) --stop-after-init --no-http

test: ## Installe ou met à jour MODULE sur DB et lance ses tests : make test MODULE=mon_module DB=test
	@test -n "$(MODULE)" || (echo "Usage : make test MODULE=mon_module [DB=odoo]" && exit 1)
	$(COMPOSE) exec odoo odoo -d $(DB) -i $(MODULE) -u $(MODULE) --test-enable --test-tags=/$(MODULE) --stop-after-init --http-port=$(TEST_HTTP_PORT)

test-fresh: ## Teste MODULE sur une base neuve TEST_DB (test_<module>), supprimée si les tests passent : make test-fresh MODULE=mon_module
	@test -n "$(MODULE)" || (echo "Usage : make test-fresh MODULE=mon_module [TEST_DB=test_mon_module]" && exit 1)
	$(DROP_TEST_DB)
	$(COMPOSE) exec odoo odoo -d $(TEST_DB) -i $(MODULE) --test-enable --test-tags=/$(MODULE) --stop-after-init --http-port=$(TEST_HTTP_PORT)
	$(DROP_TEST_DB)

# Le zip passe par la sortie standard : sous Linux, l'utilisateur odoo du conteneur ne peut pas écrire dans un dossier de l'hôte.
# Il s'appelle DB.part tant qu'il n'est pas complet ; umask 077 : lisible par vous seul.
backup: ## Sauvegarde la base DB et son filestore dans BACKUP_DIR : make backup DB=odoo
	@umask 077; mkdir -p "$(BACKUP_DIR)"; \
	$(COMPOSE) exec -T odoo odoo db dump "$(DB)" > "$(BACKUP_DIR)/$(DB).part" \
	  || { echo "Échec de la sauvegarde de $(DB) : ne pas utiliser $(BACKUP_DIR)/$(DB).part" >&2; exit 1; }; \
	f="$(BACKUP_DIR)/$(DB)-$$(date +%Y%m%d-%H%M%S).zip"; mv "$(BACKUP_DIR)/$(DB).part" "$$f" && echo "Sauvegarde : $$f"

# Odoo refuse de charger une sauvegarde dans une base qui existe déjà. --move garde l'identifiant de la base (même base, déplacée).
# Le zip contient toutes les données : il est effacé du conteneur, que la restauration réussisse ou non.
restore: ## Restaure FILE dans une nouvelle base DB : make restore FILE=backups/odoo-….zip DB=odoo_restauree
	@test -f "$(FILE)" || (echo "Usage : make restore FILE=backups/odoo-….zip DB=odoo_restauree" && exit 1)
	$(COMPOSE) exec -T odoo sh -c 'umask 077; trap "rm -f /tmp/restore.zip" EXIT; cat > /tmp/restore.zip && odoo db load --move "$$1" /tmp/restore.zip' _ "$(DB)" < "$(FILE)"

copy: ## Copie DB vers une base de test neutralisée TO : make copy DB=odoo TO=odoo_test
	@test -n "$(TO)" || (echo "Usage : make copy TO=odoo_test [DB=odoo]" && exit 1)
	$(COMPOSE) exec -T odoo odoo db duplicate --neutralize "$(DB)" "$(TO)"

# Depuis Odoo 19, la commande `odoo i18n export` remplace l'option --i18n-export.
# psql d'abord : jusqu'en 18, Odoo créerait une base absente au lieu de la refuser.
# Un module non installé donne un fichier sans terme : le grep le refuse et le .pot existant n'est pas touché.
I18N_EXPORT = psql -d "$$1" -qc "" && if [ -e /usr/lib/python3/dist-packages/odoo/cli/i18n.py ]; then odoo i18n export -d "$$1" -l pot -o /tmp/export.pot "$$2"; \
	else odoo -d "$$1" --modules="$$2" --i18n-export=/tmp/export.pot --stop-after-init --no-http; fi && grep -q "module: $$2" /tmp/export.pot

i18n-export: ## Écrit le modèle de traduction addons/MODULE/i18n/MODULE.pot : make i18n-export MODULE=mon_module DB=odoo
	@test -n "$(MODULE)" -a -d "addons/$(MODULE)" || (echo "Usage : make i18n-export MODULE=mon_module [DB=odoo]" && exit 1)
	@$(COMPOSE) exec -T odoo sh -c '$(I18N_EXPORT)' _ "$(DB)" "$(MODULE)" \
	  || { echo "Échec : le module $(MODULE) est-il installé sur la base $(DB) ?" >&2; exit 1; }
	@mkdir -p "addons/$(MODULE)/i18n"
	$(COMPOSE) exec -T odoo cat /tmp/export.pot > "addons/$(MODULE)/i18n/$(MODULE).pot"

help: ## Affiche cette aide
	@sed -n 's/^\([a-z0-9-]*\):.*## \(.*\)/\1|\2/p' $(firstword $(MAKEFILE_LIST)) | awk -F'|' '{ printf "%-15s %s\n", $$1, $$2 }'
