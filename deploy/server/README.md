# Server

The bot runs on one Hetzner Cloud server (cx23, Debian 13) with systemd, behind Cloudflare. Everything
here is a copy of what is installed on it, so a new server can be set up from this directory.

| What | Where on the server |
|---|---|
| `bot server`, Atlas migrations before start | `systemd/bot.service` |
| `bot job commits` every 15 min | `systemd/bot-commits.{service,timer}` |
| Daily `pg_dump` to `/var/backups/bot` (14 kept) and Cloudflare R2 | `bot-backup`, `systemd/bot-backup.{service,timer}` |
| Caddy on :80 for `bot.` and `api.go-faster.org` | `Caddyfile` → `/etc/caddy/Caddyfile` |
| Deploy entry point for CI | `bot-deploy` → `/usr/local/sbin/bot-deploy` |
| Secrets and settings | `env.example` → `/etc/bot/env`, `r2.env.example` → `/etc/bot-backup/r2.env` |
| Releases, the current one | `/opt/bot/releases/<sha>`, `/opt/bot/current` |

Postgres 18 and Redis listen on localhost only. From outside, only SSH and Caddy's port 80 are open.

## Deploys

The release workflow builds `bot`, bundles it with `migrations/` and pipes the bundle over SSH:

```
ssh root@$DEPLOY_HOST <short sha> < bundle.tar.gz
```

The key in `DEPLOY_SSH_KEY` is listed in `/root/.ssh/authorized_keys` as
`command="/usr/local/sbin/bot-deploy",restrict`, so it can do nothing else. `bot-deploy` unpacks the
bundle into a new release, points `/opt/bot/current` at it, restarts `bot.service` and waits for
`/probe/ready`. If that doesn't answer in 30 s, it switches back to the previous release.

Caddy health-checks `/probe/ready` every 250 ms and holds requests for up to 60 s while the bot isn't
ready, so a deploy doesn't fail requests: they take a second or two longer.

## Backups

`bot-backup.timer` runs `bot-backup` daily: `pg_dump` into `/var/backups/bot` (the last 14 kept), then
the same file to the Cloudflare R2 bucket `go-faster-bot-backups` with a plain signed `curl` PUT.

The bucket expires objects after 31 days and locks them for 30: nothing, the server's key included,
can delete or overwrite a backup in that time. The key only has object read and write on this bucket.

Restore: `pg_restore --no-owner --clean --if-exists -d "$DATABASE_URL" faster-YYYY-MM-DDTHHMM.dump`.

## A new server

1. Create a Debian 13 server, copy this directory to it, run `./setup.sh` as root.
2. Fill `/etc/bot/env` (see `env.example`) and `/etc/bot-backup/r2.env` (see `r2.env.example`).
3. Create the database: a role and a database `faster` owned by it, matching `DATABASE_URL`.
4. Restore data, if any: `pg_restore --no-owner -d "$DATABASE_URL" faster.dump`.
5. Add the CI key: generate one, put the public key into `/root/.ssh/authorized_keys` with the forced
   command above, and set the `prod` environment secrets `DEPLOY_SSH_KEY`, `DEPLOY_KNOWN_HOSTS`
   (`ssh-keyscan -t ed25519 <address>`) and `DEPLOY_HOST`.
6. Run the release workflow, then point the Cloudflare records (proxied) at the server.

Never run two bots with the same token: stop the old one before the new one starts.
