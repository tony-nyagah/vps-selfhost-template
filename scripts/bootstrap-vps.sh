#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
  echo "Run as a regular sudo-capable user: containers run rootless." >&2
  exit 1
fi

# 1. System updates & baseline security tools
sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
  ufw fail2ban curl git ca-certificates rsync \
  podman docker-compose-v2 netavark aardvark-dns uidmap dbus-user-session

# `podman compose` (Podman 4.7+, Ubuntu 24.04+) hands off to Compose v2 over the Podman socket
podman_ver="$(podman version --format '{{.Client.Version}}')"
if [[ "$(printf '%s\n4.7.0\n' "$podman_ver" | sort -V | head -n1)" != "4.7.0" ]]; then
  echo "Podman $podman_ver is too old: need 4.7+ for 'podman compose' (use Ubuntu 24.04 or newer)." >&2
  exit 1
fi

# 2. Configure firewall (SSH, HTTP, HTTPS only)
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw allow 443/udp
sudo ufw --force enable

# 3. fail2ban: enable the sshd jail explicitly
sudo tee /etc/fail2ban/jail.d/sshd.local >/dev/null <<'JAIL'
[sshd]
enabled = true
maxretry = 5
findtime = 10m
bantime = 1h
JAIL
sudo systemctl enable --now fail2ban
sudo systemctl restart fail2ban

# 4. Rootless Podman: allow binding 80/443 and keep containers running after logout
echo "net.ipv4.ip_unprivileged_port_start=80" | sudo tee /etc/sysctl.d/99-rootless-ports.conf >/dev/null
sudo sysctl --system >/dev/null
sudo loginctl enable-linger "$USER"
# Restarts containers with a restart policy after a reboot
systemctl --user enable --now podman-restart.service \
  || echo "WARN: could not enable podman-restart.service; run it from a full login session (not su/sudo)." >&2
# API socket that Compose v2 uses; recreate it if the file went missing
systemctl --user enable --now podman.socket \
  || echo "WARN: could not enable podman.socket; run it from a full login session (not su/sudo)." >&2

# 5. Create shared edge proxy network
podman network exists proxy_net || podman network create proxy_net

echo "VPS bootstrap complete."
