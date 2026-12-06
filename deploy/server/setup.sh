#!/bin/bash
# Sets up a fresh Debian 13 server for the bot. Run as root from this directory; safe to run again.
# The secrets (/etc/bot/env), the database and the CI deploy key are not here: see README.md.
set -euo pipefail
cd "$(dirname "$0")"

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl ca-certificates gnupg postgresql-common redis-server caddy unattended-upgrades
# Postgres 18 from the PostgreSQL repository: Debian 13 ships 17.
/usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y
apt-get install -y -qq postgresql-18
curl -fsSL -o /usr/local/bin/atlas https://release.ariga.io/atlas/atlas-linux-amd64-latest
chmod 755 /usr/local/bin/atlas

# The bot dials "redis:6379", and DATABASE_URL names the host "postgresql".
grep -q '^127.0.0.1 redis postgresql$' /etc/hosts || echo '127.0.0.1 redis postgresql' >> /etc/hosts

id bot >/dev/null 2>&1 || useradd --system --home /var/lib/bot --create-home --shell /usr/sbin/nologin bot
install -d -m 750 -o root -g bot /etc/bot
install -d -m 755 /opt/bot/releases
install -d -m 700 -o postgres /var/backups/bot /etc/bot-backup
[ -e /etc/bot-backup/r2.env ] || install -m 600 -o postgres r2.env.example /etc/bot-backup/r2.env
[ -e /etc/bot/env ] || install -m 640 -o root -g bot env.example /etc/bot/env

install -m 644 systemd/* /etc/systemd/system/
install -m 755 bot-deploy bot-backup /usr/local/sbin/
install -m 644 Caddyfile /etc/caddy/Caddyfile

systemctl daemon-reload
systemctl reload caddy
systemctl enable bot.service bot-commits.timer bot-backup.timer
echo "Next: fill /etc/bot/env and /etc/bot-backup/r2.env, create the database, deploy a release (README.md)."
