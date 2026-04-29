# 03 — Immich setup

[Immich](https://immich.app) is a self-hosted photo and video manager that fills the Google Photos shape: mobile auto-backup, face grouping, semantic search, timeline view, sharing. It's actively developed and has a solid mobile app on both iOS and Android.

## Layout

```
~/docker/immich/
├── docker-compose.yml   # service definitions
├── .env                 # version, paths, DB password
├── library/             # ext4, container-owned uploads
└── postgres/            # ext4, Immich database files
```

The `docker-compose.yml` and `.env.example` in this repo are the sanitized versions of what's actually running. Copy both to `~/docker/immich/` and rename `.env.example` to `.env`.

## .env

```
UPLOAD_LOCATION=./library
DB_DATA_LOCATION=./postgres
IMMICH_VERSION=v2
DB_PASSWORD=CHANGE_ME_TO_A_SECURE_PASSWORD
DB_USERNAME=postgres
DB_DATABASE_NAME=immich
```

Two things to change before first run:

1. **`DB_PASSWORD`** — random alphanumeric (no special chars, Postgres init script doesn't quote it). Generate with `openssl rand -hex 16`.
2. **`IMMICH_VERSION`** — pin to a specific release like `v2.7.4` if you want reproducibility. `v2` floats at the latest stable in the v2 line. `release` floats at the latest stable overall (occasionally breaking).

## docker-compose.yml — key bits

The two-mount pattern from [docs/02](02-mounting-the-drive.md):

```yaml
immich-server:
  volumes:
    - ${UPLOAD_LOCATION}:/data         # ext4, RW — mobile uploads land here
    - /etc/localtime:/etc/localtime:ro # match host timezone
    - /mnt/storage:/mnt/storage:ro     # exFAT, RO — existing library
  ports:
    - '2283:2283'
```

Port `2283` is bound on all interfaces so Tailscale peers can reach it directly without going through the tunnel. If you want to lock it down further, change to `127.0.0.1:2283:2283` and reach it only via the Cloudflare tunnel or `ssh -L`.

## The ML container — read this before enabling

The `immich_machine_learning` service runs the models behind face recognition, smart search ("photos of dogs at the beach"), and CLIP embeddings. On a CPU-only machine with 4 cores and 16GB RAM:

- During initial indexing of a 2TB library, it pegs CPU at 300%+ for hours.
- The `immich_server` container's healthcheck starts failing because Postgres can't get scheduled.
- Cloudflare returns 524 timeouts on `photos.yourdomain.com`.

I disabled the ML service entirely on this hardware (the compose file ships with it commented out). Immich still runs perfectly — you just lose face grouping and semantic search. Manual albums, timeline browsing, EXIF, location, tag-based search all still work.

Re-enable the ML container only when:

1. You have GPU acceleration available, **or**
2. Your initial indexing pass is done and the library is mostly stable, so ML only runs on incremental new uploads.

To enable with GPU later, uncomment the `immich-machine-learning` block and the `extends:` block, and pick the right flavor — `cuda` for NVIDIA, `rocm` for AMD, `openvino` for Intel iGPUs, `armnn` for Raspberry Pi-class ARM, `rknn` for Rockchip SBCs.

## First boot

```bash
cd ~/docker/immich
docker compose up -d
docker compose ps
```

All four (or three, without ML) containers should show as healthy within a minute or two. Watch the server logs while it comes up:

```bash
docker compose logs -f immich-server
```

Wait for `Immich Server is listening on http://[::]:2283`. Open `http://<server-ip>:2283` over Tailscale (or `http://localhost:2283` if you're SSH'd in with port forwarding). Run through onboarding, create the admin account.

## Add the external library

In the admin UI: **Administration → External Libraries → Create Library**.

- **Owner**: your admin user
- **Import paths**: `/mnt/storage` (or a subdirectory like `/mnt/storage/photos`)
- **Exclusion patterns**: leave blank to start

Click Save, then **Scan Library**. Immich will walk the entire path, read EXIF, generate thumbnails, and (if ML is enabled) run face/object detection. On 2TB this took several hours on the original laptop and finished overnight.

While indexing, the server may report itself as "unhealthy" in `docker ps`. That's the healthcheck timing out under load — it goes away once indexing settles.

## What lands where

| Type of data           | Location                              | Filesystem |
|-----------------------|---------------------------------------|------------|
| Existing footage       | `/mnt/storage/...`                   | exFAT, RO  |
| New uploads from phone | `~/docker/immich/library/upload/...` | ext4, RW   |
| Thumbnails / transcodes| `~/docker/immich/library/thumbs/...` | ext4, RW   |
| Database               | `~/docker/immich/postgres/...`        | ext4, RW   |

The mobile app uploads new photos to the library volume, **not** back to the external drive. If you want everything in one place eventually, periodically rsync `~/docker/immich/library/upload/` onto the external drive and re-scan.

Next: [04 — Nextcloud setup](04-nextcloud-setup.md).
