# 05 — Jellyfin setup

[Jellyfin](https://jellyfin.org) is the open-source Plex. Point it at a folder of video files, it builds a library with metadata, posters, and trailers from TheMovieDB, then streams to a browser, phone, or smart TV. No account, no subscription, no telemetry.

## Layout

```
~/docker/jellyfin/
├── docker-compose.yml
├── config/        # Jellyfin's settings, library DB, user accounts
└── cache/         # transcoding cache, image thumbnails
```

`config/` and `cache/` are bind-mounted (not named volumes) so it's easy to back up the whole Jellyfin state with one `tar`.

## Compose file — key bits

```yaml
jellyfin:
  ports:
    - "127.0.0.1:8096:8096"           # bound to loopback only
  volumes:
    - ./config:/config
    - ./cache:/cache
    - /mnt/storage:/media:ro          # external library, read-only
  environment:
    - JELLYFIN_PublishedServerUrl=https://tv.yourdomain.com
```

Three things worth noting:

1. **Port bound to `127.0.0.1:8096`** — Jellyfin is reachable only from the host. Public access goes through Cloudflare Tunnel; private access goes through Tailscale (which sees `127.0.0.1` as the server's own loopback when forwarding). This avoids accidentally exposing port 8096 directly on the LAN.
2. **`/mnt/storage:/media:ro`** — same read-only library pattern as Immich and Nextcloud. Jellyfin scans whatever's already on the drive.
3. **`JELLYFIN_PublishedServerUrl`** — the base URL Jellyfin inserts into client redirects, share links, and the Cast functionality. Set this to your public hostname or you'll get "the server returned a relative URL" errors when casting.

## First boot

```bash
cd ~/docker/jellyfin
docker compose up -d
docker compose logs -f jellyfin
```

Wait for the line that says Jellyfin is listening on port 8096. Then open `http://<server-ip>:8096` (over Tailscale — the loopback bind means you can't reach it from the LAN unless you SSH-forward).

Onboarding asks you to:

1. Pick a language.
2. Create an admin user.
3. **Add a media library.** Pick a content type (Movies / Shows / Music / Mixed), then **Add Folder** and point it at `/media` — that's the in-container path that maps to `/mnt/storage` on the host.
4. Pick a metadata language and provider (TheMovieDB is the default and fine).
5. Allow remote connections: **Yes** (the tunnel needs this).

Jellyfin starts scanning. Smaller libraries (a few hundred files) finish in minutes. Bigger ones go in the background.

## Hardware acceleration (later)

On the Acer Nitro with the GTX 1660 Ti, Jellyfin can use NVENC for transcoding — pushing 4K → 1080p H.264 to a phone over the tunnel without melting the CPU. The setup:

1. Install the NVIDIA Container Toolkit on the host (`sudo apt install nvidia-container-toolkit`).
2. Add `runtime: nvidia` and the relevant `deploy.resources.reservations.devices` block to the compose file.
3. In Jellyfin: **Dashboard → Playback → Transcoding → Hardware acceleration → NVENC**.

This isn't wired up yet on this homelab — it's on the roadmap once GPU passthrough is sorted. The repo's compose file deliberately leaves it out so the default works on any machine.

## Casting & remote playback

Jellyfin has clients for basically every device:

- **Web** — works in any browser, no plugin needed.
- **iOS / Android** — official apps.
- **Apple TV / Roku / Fire TV** — third-party clients, all open-source.
- **Smart TVs** — many recent Samsung/LG TVs have Jellyfin in their app store.

For TV clients on the same LAN, point them at the Tailscale IP — better throughput than the tunnel and no edge timeout for long playback sessions.

Next: [06 — Cloudflare Tunnel](06-cloudflare-tunnel.md).
