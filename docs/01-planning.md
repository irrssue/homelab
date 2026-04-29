# 01 — Planning & domain purchase

The starting point: a 2TB external SSD full of photos and footage from Vietnam, San Francisco, and a couple of years of Sony ZV-E10 shoots, plus a homelab laptop running Ubuntu Server gathering dust. The goal was to plug the drive into the laptop and make its contents accessible from anywhere — phone, MacBook, browser — without paying Google or Dropbox a recurring fee.

## What to self-host

Three services covered everything I actually used cloud storage for:

| Need              | Self-hosted equivalent | Why this one                                                  |
|-------------------|------------------------|---------------------------------------------------------------|
| Google Photos     | **Immich**             | Active development, mobile auto-backup, face/object search    |
| Google Drive      | **Nextcloud**          | The de-facto open-source choice, mobile + desktop sync        |
| Plex / Netflix    | **Jellyfin**           | Fully FOSS, no account required, transcodes to phones / TVs   |

All three are Docker-friendly and well-documented. All three accept "give me read-only access to a folder of existing media" as a first-class workflow, which matters because the 2TB drive already had years of files on it.

## How to expose them

Two competing options for remote access:

| Option              | Public URL? | Free? | Throughput            | Use for                          |
|---------------------|-------------|-------|-----------------------|----------------------------------|
| **Tailscale**       | No (private)| Yes   | Full LAN/WAN speed    | Bulk uploads, personal devices   |
| **Cloudflare Tunnel** | Yes       | Yes   | Capped by 100s edge timeout | Public links, sharing, mobile browser |

I chose **both**. Tailscale handles the path my own devices use (iPhone backing up photos to Immich, MacBook syncing files via Nextcloud client). Cloudflare Tunnel handles the public-facing path so I can send a link to someone or browse from a friend's laptop.

The 100-second Cloudflare edge timeout is real and unavoidable on the free tier. It bites uploads, not downloads, so as long as you push bulk traffic over Tailscale you'll never hit it.

## Domain

Bought `irrssue.com` through Cloudflare Registrar for **$10.46/year** — at-cost pricing, no markup, and DNS is already on Cloudflare so the tunnel setup is one click instead of a registrar transfer.

The portfolio site at `irrssue.github.io` was already pointed at `irrssue.com` as a custom domain, so the apex stays as the portfolio and the homelab services live on subdomains:

- `photos.irrssue.com` → Immich
- `drive.irrssue.com`  → Nextcloud
- `tv.irrssue.com`     → Jellyfin

## Cost

| Item                    | Cost     | Recurring |
|-------------------------|----------|-----------|
| `yourdomain.com`        | ~$10/yr  | yearly    |
| Cat-8 Ethernet cable    | ~$7      | one-time  |
| Tailscale (free tier)   | $0       | —         |
| Cloudflare Tunnel       | $0       | —         |
| Immich / Nextcloud / Jellyfin | $0 | —         |
| Hardware                | $0 (had it) | —      |

Total recurring: **~$10/year**. Total one-time: **~$7**.

Next: [02 — Mounting the drive](02-mounting-the-drive.md).
