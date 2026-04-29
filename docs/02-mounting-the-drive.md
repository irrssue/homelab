# 02 — Mounting the 2TB external drive

The single most important architectural decision in the whole stack: **the external drive is mounted read-only into containers, and containers write to ext4 volumes on the system disk.** Once you understand why, everything else falls out naturally.

## Identify the drive

Plug it in, then:

```bash
lsblk -f
```

You'll see something like:

```
sdb
└─sdb1  exfat   SSD   XXXX-XXXX   /
```

Note three things: the device path (`/dev/sdb1`), the filesystem (`exfat`), and the UUID (the `XXXX-XXXX` part — yours will be something like `B2C0-1234`). You'll use the UUID — never the device path — in fstab, because device names are not stable across reboots.

## Install exFAT support

Ubuntu Server doesn't ship exFAT by default:

```bash
sudo apt update
sudo apt install -y exfat-fuse exfatprogs
```

(`exfatprogs` is the modern replacement for the older `exfat-utils`. Either works on recent Ubuntu.)

## Test mount

```bash
sudo mkdir -p /mnt/storage
sudo mount /dev/sdb1 /mnt/storage
ls /mnt/storage
```

You should see your existing files. If you do, unmount and move on:

```bash
sudo umount /mnt/storage
```

## Permanent mount via fstab

Append this line to `/etc/fstab` (replace the UUID with yours):

```
UUID=YOUR-DRIVE-UUID /mnt/storage exfat defaults,uid=1000,gid=1000,nofail 0 0
```

The flags matter:

- **`uid=1000,gid=1000`** — exFAT has no concept of Linux ownership, so the kernel fakes it at mount time by claiming everything is owned by this UID/GID. Set it to the user your containers run as (typically the first non-root user, UID 1000).
- **`nofail`** — if the drive is unplugged, **don't block boot**. Without this, an unplugged drive drops a headless server into emergency mode and you'll need to plug in a monitor to recover. This is the single most-skipped flag and the single most-painful omission.

Apply without rebooting:

```bash
sudo systemctl daemon-reload
sudo mount -a
```

If `mount -a` is silent, it worked. If it complains, fix the fstab line before rebooting.

## Why the drive must be read-only inside containers

Here's what happens if you don't do this. You point Immich's `UPLOAD_LOCATION` at `/mnt/storage/immich-uploads`, run `docker compose up`, and Immich tries to `chown` its data directory to its container UID. exFAT has no UID/GID/mode bits to set. The kernel returns `EPERM`. The container exits in a loop. There is no fix — there's only a workaround.

The workaround is to split storage into two roles:

| Role             | Filesystem | Path             | Mounted into container as |
|------------------|------------|------------------|---------------------------|
| **Library**      | exFAT      | `/mnt/storage`   | `:ro` (read-only)         |
| **Working set** | ext4       | `./library`, `./postgres` (next to compose file) | read-write |

Containers can scan, index, and serve everything on the read-only library — that's millions of photos and hundreds of gigs of footage in my case — without ever needing to write to it. Anything they *do* need to write (thumbnails, transcodes, the Postgres database, new uploads from the mobile app) lands on the system's ext4 disk where Linux permissions work normally.

This pattern shows up in every compose file in this repo:

```yaml
volumes:
  - ${UPLOAD_LOCATION}:/data        # ext4, read-write
  - /mnt/storage:/mnt/storage:ro    # exFAT, read-only
```

## "Should I just reformat the drive to ext4?"

Maybe! If the drive is empty or you're willing to reformat:

- **Yes, reformat to ext4** if the drive will only ever be plugged into this server. You get full Linux permissions and you can drop the read-only restriction.
- **Keep exFAT** if the drive needs to stay cross-platform (you sometimes plug it into a Mac or Windows machine to dump footage). The read-only pattern handles this case cleanly.

I kept it on exFAT because the drive doubles as a sneakernet target when I dump footage off the camera on a laptop that isn't the server.

Next: [03 — Immich setup](03-immich-setup.md).
