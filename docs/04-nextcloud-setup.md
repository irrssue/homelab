# 04 — Nextcloud setup

[Nextcloud](https://nextcloud.com) is the closest open-source equivalent to Google Drive: file sync across devices, web UI for browsing, sharing links, contacts, calendars, the whole productivity-suite stack if you want it. For this homelab the only feature that matters is file sync and exposing the existing 2TB library as browsable storage.

## Layout

```
~/docker/nextcloud/
└── docker-compose.yml
```

Nextcloud manages its own data inside Docker named volumes (`nextcloud_data`, `db_data`), so there's no `library/` or `postgres/` subdirectory to manage manually. Backups are a `docker compose exec` away — see [docs/08](08-troubleshooting.md).

## Compose file — key bits

The full sanitized version is in [`nextcloud/docker-compose.yml`](../nextcloud/docker-compose.yml). Things to look at:

```yaml
nextcloud:
  ports:
    - "8080:80"
  volumes:
    - nextcloud_data:/var/www/html        # named volume on ext4
    - /mnt/storage:/mnt/storage           # external drive, mounted in
  environment:
    - MYSQL_HOST=db
    - MYSQL_DATABASE=nextcloud
    - MYSQL_USER=nextcloud
    - MYSQL_PASSWORD=CHANGE_ME_TO_A_SECURE_PASSWORD
    - NEXTCLOUD_TRUSTED_DOMAINS=drive.yourdomain.com localhost
  depends_on:
    - db
```

Two things to change before first run:

1. **All three `MYSQL_*` passwords plus `MYSQL_ROOT_PASSWORD`** in the `db` service. Use the same value for the user password in both blocks (they have to match) and a different one for root.
2. **`NEXTCLOUD_TRUSTED_DOMAINS`** — set to your real subdomain. Nextcloud will refuse to load over any hostname that isn't on this list, returning a "Not trusted domain" error page. `localhost` is included so you can hit it directly during setup.

## First boot

```bash
cd ~/docker/nextcloud
docker compose up -d
docker compose logs -f nextcloud
```

First boot does a chunk of one-time setup (downloads PHP extensions, initializes the database, runs migrations). Wait for `apache2 -D FOREGROUND` and a steady state in the logs.

Open `http://<server-ip>:8080`. The setup page asks for an admin username/password and which database to use — pick **MySQL/MariaDB** and fill in:

- Database user: `nextcloud`
- Database password: (the one you set in compose)
- Database name: `nextcloud`
- Host: `db` (the compose service name — Docker DNS resolves it)

Click finish. Wait. The next page is your dashboard.

## Expose `/mnt/storage` as External Storage

This is the bit that makes Nextcloud useful for a homelab:

1. **Apps → Disabled apps → External storage support → Enable.** Built-in app, no install needed.
2. **Settings (top-right) → Administration → External storages.**
3. **Add storage:**
   - Folder name: `Library` (or whatever you want it called in the UI)
   - External storage: `Local`
   - Configuration: `/mnt/storage`
   - Available for: your admin user (or all users)

Save. Back in Files, you'll see a new top-level folder called `Library` containing the entire 2TB drive, browsable from the web UI and syncable from desktop/mobile clients.

## Mobile + desktop sync clients

- **Desktop**: [Nextcloud Desktop](https://nextcloud.com/install/#install-clients) — picks up `drive.yourdomain.com` once the tunnel is live.
- **iOS / Android**: Nextcloud app from the App Store / Play Store. Same login flow.

Mobile clients are happy to use the public URL (`drive.yourdomain.com`) for browsing, but for **bulk uploads** point them at the Tailscale IP instead — the 100-second Cloudflare edge timeout will eat any large transfer over the tunnel. See [docs/07](07-tailscale.md).

Next: [05 — Jellyfin setup](05-jellyfin-setup.md).
