# VPS Self-Host Template

A starter layout for hosting several web apps on a single Linux VPS with **rootless Podman**, **Caddy**, and **GitHub Actions**. Each app gets its own `compose.yml`, its own `.env`, and its own Postgres on a private network. Caddy handles HTTPS automatically.

```mermaid
flowchart LR
    Client([HTTPS Client]) -->|80/443| Caddy[Caddy\nAuto-TLS + Security Headers]
    subgraph proxy_net [proxy_net]
        Caddy --> App1[app one]
        Caddy --> App2[app two]
    end
    subgraph internal [per-app internal networks]
        App1 --> DB1[(Postgres)]
        App2 --> DB2[(Postgres)]
    end
```

## Layout

| Path | Purpose |
| --- | --- |
| `stacks/core/` | Caddy edge proxy |
| `stacks/_template/` | Starting point copied by `make new-app` |
| `stacks/<app>/` | One directory per app: `compose.yml`, `.env` |
| `caddy/sites/<app>.caddy` | One Caddy site block per app |
| `scripts/` | VPS bootstrap and Postgres backup |
| `.github/workflows/deploy.yml` | SSH deploy on push to `main` |

## Usage

Set up the VPS with `scripts/bootstrap-vps.sh`, copy `.env.example` to `.env`, then:

```bash
make up-core                                         # start Caddy
make new-app NAME=blog DOMAIN=blog.example.com       # scaffold an app
nano stacks/blog/.env
make up APP=blog && make reload-caddy
```

| Command | What it does |
| --- | --- |
| `make deploy [APP=name]` | pull and restart core and all apps, or one app |
| `make up APP=name` / `make down APP=name` | start or stop one app |
| `make logs APP=name` | tail logs (`APP=core` for the proxy) |
| `make backup` | dump every Postgres container labelled `selfhost.backup=postgres` |

Container names are DNS names on the shared `proxy_net`, so they must be unique per app. `new-app` handles that.

## Notes

* Rootless Podman means no root daemon. The bootstrap script sets the sysctl that lets it bind ports 80 and 443.
* Backups land on the same disk by default. Set `OFFSITE_RSYNC_TARGET` before you rely on them.
* The deploy workflow expects the repo already cloned on the VPS and these GitHub settings: secrets `VPS_HOST`, `VPS_USER`, `VPS_SSH_KEY`, `VPS_KNOWN_HOSTS`, and an optional variable `DEPLOY_PATH`.
* Cloud firewalls, DNS, first-deploy walkthroughs and troubleshooting depend on your provider and are not covered here.
