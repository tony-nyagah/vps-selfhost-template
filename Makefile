COMPOSE ?= podman compose
CORE     = $(COMPOSE) -p core --env-file .env -f stacks/core/compose.yml
# Every stacks/<dir> except core and _template
APPS    := $(filter-out core _template,$(notdir $(patsubst %/,%,$(wildcard stacks/*/))))
# $(call app,blog) -> compose invocation for stacks/blog
app      = $(COMPOSE) -p $(1) --env-file stacks/$(1)/.env -f stacks/$(1)/compose.yml

.PHONY: up-core new-app up down logs deploy backup reload-caddy ps

up-core:
	podman network exists proxy_net || podman network create proxy_net
	$(CORE) up -d

# make new-app NAME=blog DOMAIN=blog.example.com [PORT=8000]
new-app:
	@test -n "$(NAME)" -a -n "$(DOMAIN)" || { echo "usage: make new-app NAME=blog DOMAIN=blog.example.com"; exit 1; }
	@test ! -e stacks/$(NAME) || { echo "stacks/$(NAME) already exists"; exit 1; }
	mkdir -p stacks/$(NAME) caddy/sites
	sed 's/example-app/$(NAME)/g; s/example-db/$(NAME)-db/g' stacks/_template/compose.yml > stacks/$(NAME)/compose.yml
	sed 's/example-app/$(NAME)/g' stacks/_template/.env.example > stacks/$(NAME)/.env.example
	cp stacks/$(NAME)/.env.example stacks/$(NAME)/.env
	sed 's/app\.example\.com/$(DOMAIN)/; s/example-app/$(NAME)/; s/:8000/:$(or $(PORT),8000)/' stacks/_template/site.caddy > caddy/sites/$(NAME).caddy
	@echo "Edit stacks/$(NAME)/.env, then: make up APP=$(NAME) && make reload-caddy"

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

# make deploy            -> core + every app that has a stacks/<app>/.env
# make deploy APP=blog   -> core + just that app
deploy: up-core
	@for a in $(or $(APP),$(APPS)); do \
	  if [ -f stacks/$$a/.env ]; then \
	    echo "==> $$a"; \
	    $(COMPOSE) -p $$a --env-file stacks/$$a/.env -f stacks/$$a/compose.yml pull && \
	    $(COMPOSE) -p $$a --env-file stacks/$$a/.env -f stacks/$$a/compose.yml up -d || exit 1; \
	  else echo "skip $$a (no .env)"; fi; \
	done
	podman image prune -f
	$(MAKE) reload-caddy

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
