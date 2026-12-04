COMPOSE ?= podman compose
export COMPOSE
CORE     = $(COMPOSE) -p core --env-file .env -f stacks/core/compose.yml
# Every stacks/<dir> except core and the _template* scaffolds
APPS    := $(filter-out core _%,$(notdir $(patsubst %/,%,$(wildcard stacks/*/))))
# $(call app,blog) -> compose invocation for stacks/blog
app      = $(COMPOSE) -p $(1) --env-file stacks/$(1)/.env -f stacks/$(1)/compose.yml
# DB=none scaffolds an app without Postgres
TEMPLATE = _template$(if $(filter none,$(DB)),-nodb)
PRUNE   ?= podman image prune -f

.PHONY: up-core deploy-core new-app up down logs deploy deploy-changed backup reload-caddy ps

# Start Caddy if it is not running. Never restarts a running proxy.
up-core:
	podman network exists proxy_net || podman network create proxy_net
	$(CORE) up -d --no-recreate

# Apply a change to stacks/core/compose.yml (image bump, ports): recreates Caddy.
deploy-core:
	podman network exists proxy_net || podman network create proxy_net
	$(CORE) pull
	$(CORE) up -d --force-recreate

# make new-app NAME=blog DOMAIN=blog.example.com [PORT=8000] [DB=none]
new-app:
	@test -n "$(NAME)" -a -n "$(DOMAIN)" || { echo "usage: make new-app NAME=blog DOMAIN=blog.example.com [PORT=8000] [DB=none]"; exit 1; }
	@echo "$(NAME)" | grep -Eq '^[a-z0-9][a-z0-9-]*$$' || { echo "NAME must be lowercase letters, digits and dashes"; exit 1; }
	@test ! -e stacks/$(NAME) || { echo "stacks/$(NAME) already exists"; exit 1; }
	mkdir -p stacks/$(NAME) caddy/sites
	sed 's/example-app/$(NAME)/g; s/example-db/$(NAME)-db/g' stacks/$(TEMPLATE)/compose.yml > stacks/$(NAME)/compose.yml
	sed 's/example-app/$(NAME)/g; s/^APP_PORT=.*/APP_PORT=$(or $(PORT),8000)/' stacks/$(TEMPLATE)/.env.example > stacks/$(NAME)/.env.example
	cp stacks/$(NAME)/.env.example stacks/$(NAME)/.env
	sed 's/app\.example\.com/$(DOMAIN)/; s/example-app/$(NAME)/; s/:8000/:$(or $(PORT),8000)/' stacks/_template/site.caddy > caddy/sites/$(NAME).caddy
	@echo "Next: commit stacks/$(NAME)/ and caddy/sites/$(NAME).caddy; edit stacks/$(NAME)/.env on the VPS."

up:
	@test -n "$(APP)" || { echo "usage: make up APP=<name>"; exit 1; }
	$(call app,$(APP)) up -d

down:
	@test -n "$(APP)" || { echo "usage: make down APP=<name>"; exit 1; }
	$(call app,$(APP)) down

# make logs APP=blog   (APP=core for the proxy)
logs:
	@test -n "$(APP)" || { echo "usage: make logs APP=<name|core>"; exit 1; }
	$(COMPOSE) -p $(APP) logs -f --tail=100

# make deploy            -> start Caddy if needed, then pull + recreate every app that has a .env
# make deploy APP=blog   -> start Caddy if needed, then pull + recreate only blog
# Each deployed app restarts briefly; apps that are not deployed are untouched.
deploy: up-core
	@for a in $(or $(APP),$(APPS)); do \
	  if [ -f stacks/$$a/.env ] || [ -n "$(APP)" ]; then ./scripts/deploy-app.sh $$a || exit 1; \
	  else echo "skip $$a (no .env)"; fi; \
	done
	$(PRUNE)
	$(MAKE) reload-caddy

# make deploy-changed SINCE=<commit>  -> deploy only apps changed between SINCE and HEAD (what CI runs)
deploy-changed:
	@test -n "$(SINCE)" || { echo "usage: make deploy-changed SINCE=<commit>"; exit 1; }
	./scripts/deploy-changed.sh $(SINCE)
	$(PRUNE)

# Back up every container labelled selfhost.backup=postgres
backup:
	@for c in $$(podman ps --filter label=selfhost.backup=postgres --format '{{.Names}}'); do \
	  ./scripts/backup-postgres.sh $$c || exit 1; \
	done

reload-caddy:
	podman exec core-caddy caddy validate --config /etc/caddy/Caddyfile
	podman exec core-caddy caddy reload --config /etc/caddy/Caddyfile

ps:
	podman ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
