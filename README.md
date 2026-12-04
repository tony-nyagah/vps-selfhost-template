# VPS Self-Host Template

Host several web apps on one VPS with **rootless Podman**, **Caddy** and **GitHub Actions**. Each app is its own Compose project with its own `.env`. One shared Caddy routes HTTPS by hostname and is the only container that publishes host ports. A push deploys only the apps it changed.

```mermaid
flowchart LR
    Client([HTTPS]) -->|80/443| Caddy[Caddy\nAuto-TLS + Security Headers]
    subgraph proxy_net [proxy_net]
        Caddy --> App1[app one]
        Caddy --> App2[app two]
    end
    GH[GitHub Actions] -->|SSH| VPS[(VPS)]
```

## Layout

| Path | Purpose |
| --- | --- |
| `stacks/core/` | Caddy edge proxy |
| `stacks/_template/`, `stacks/_template-nodb/` | scaffolds copied by `make new-app` (with or without Postgres) |
| `stacks/<app>/` | one directory per app: `compose.yml`, `.env.example`, and a `.env` that is never committed |
| `caddy/sites/<app>.caddy` | one Caddy site block per app |
| `scripts/` | VPS bootstrap, deploy and backup scripts |
| `.github/workflows/deploy.yml` | SSH deploy |

Commit each app's `compose.yml`, `.env.example` and Caddy site file. Create the real `.env` on the VPS.

## Usage

```bash
make up-core                                                         # start Caddy
make new-app NAME=blog DOMAIN=blog.example.com PORT=8081 DB=none     # scaffold an app
make deploy APP=blog                                                 # pull + recreate just that app
```

| Command | What it does |
| --- | --- |
| `make deploy` | start Caddy if needed, then pull and recreate every app that has a `.env` |
| `make deploy APP=name` | the same, for one app |
| `make deploy-changed SINCE=<commit>` | recreate only apps changed since a commit (what CI runs on push) |
| `make up APP=name`, `make down APP=name`, `make logs APP=name` | manage one app |
| `make backup` | dump every Postgres container labelled `selfhost.backup=postgres` |

Container names are DNS names on the shared `proxy_net`, so they must be unique per app. `make new-app` handles that.

## Notes

* Requires Ubuntu 24.04 or newer (Podman 4.7+ with Compose v2 behind `podman compose`).
* `scripts/bootstrap-vps.sh` prepares a fresh VPS. Rootless Podman gets the sysctl it needs to bind ports 80 and 443.
* The deploy workflow expects the repo already cloned on the VPS, and these GitHub settings: secrets `VPS_HOST`, `VPS_USER`, `VPS_SSH_KEY`, `VPS_KNOWN_HOSTS`, and an optional variable `DEPLOY_PATH`.
* Backups land on the same disk by default. Set `OFFSITE_RSYNC_TARGET` to copy them elsewhere.
* DNS, cloud firewalls, first-deploy walkthroughs and troubleshooting depend on your setup and are not covered here.
