# Architecture

```
                    ┌──────────────────┐
                    │   Public users   │
                    │   (browsers)     │
                    └────────┬─────────┘
                             │ HTTPS
                             ▼
                  ┌─────────────────────┐
                  │  Cloudflare DNS     │
                  │  *.yourdomain.com   │
                  └─────────┬───────────┘
                            │ CNAME → tunnel
                            ▼
                  ┌─────────────────────┐
                  │  Cloudflare Tunnel  │   (free tier)
                  │  edge POPs (QUIC)   │   100s edge timeout
                  └─────────┬───────────┘
                            │
                            │ outbound-only QUIC/HTTP2
                            │ (no inbound ports opened)
                            ▼
   ┌────────────────────────────────────────────────────┐
   │                                                    │
   │  Ubuntu Server (laptop, Ethernet)                  │
   │                                                    │
   │   cloudflared (systemd service)                    │
   │      │                                             │
   │      ├── tv.yourdomain.com    → 127.0.0.1:8096 ──┐ │
   │      ├── photos.yourdomain.com → 127.0.0.1:2283 ─┤ │
   │      └── drive.yourdomain.com → 127.0.0.1:8080 ──┤ │
   │                                                  │ │
   │   Docker network                                 ▼ │
   │   ┌────────────────────────────────────────────────┐
   │   │  jellyfin     immich_server     nextcloud      │
   │   │     │              │                │          │
   │   │     │         immich_postgres   nextcloud_db   │
   │   │     │         immich_redis                     │
   │   │     │              │                │          │
   │   │     ▼              ▼                ▼          │
   │   │  ─────────── /mnt/storage (ro) ───────────     │
   │   └────────────────────────────────────────────────┘
   │                            │                       │
   │                            ▼                       │
   │              ┌────────────────────────┐            │
   │              │ 2TB external drive     │            │
   │              │ exFAT, mounted at      │            │
   │              │ /mnt/storage via fstab │            │
   │              └────────────────────────┘            │
   │                                                    │
   └────────────────────────────────────────────────────┘
                            ▲
                            │ Tailscale overlay (WireGuard)
                            │ private, no public IPs
                            │
                ┌───────────┴────────────┐
                │  MacBook   │  iPhone   │
                │  100.x.x.x │  100.x.x.x│
                └────────────────────────┘
```

## Two paths in, two purposes

**Public path (Cloudflare Tunnel).** Anyone on the internet types
`photos.yourdomain.com` and lands on Immich. Cloudflare terminates TLS at the
edge, then forwards to a long-lived QUIC connection that `cloudflared` opens
*outbound* from the homelab. No port is forwarded on the home router. No
public IP is exposed. Bandwidth-bound by Cloudflare's free-tier 100-second
edge timeout — fine for browsing, useless for multi-GB uploads.

**Private path (Tailscale).** The homelab, laptop, and phone all join the
same Tailnet and get `100.x.x.x` IPs. Devices reach the homelab directly
over a WireGuard mesh with no edge timeout. This is the path for bulk
photo/video uploads from the iPhone Immich app and for any heavy file
transfer to Nextcloud.

## Why the 2TB drive is read-only

The drive is exFAT — it predates the Linux migration and was originally
formatted on macOS for cross-platform compatibility. exFAT has no concept of
Linux UID/GID/mode bits, so any container that tries to `chown` a file
inside it fails with `operation not permitted`.

Workaround: mount the drive read-only into containers. Immich, Nextcloud,
and Jellyfin can all *index and serve* the existing footage. Nothing writes
back. New uploads land in container-managed volumes on the system's ext4
disk, where Linux permissions work normally.

This pattern — "library on read-only external storage, working set on
ext4" — is the most important architectural decision in the whole setup.
See [`docs/02-mounting-the-drive.md`](docs/02-mounting-the-drive.md).
