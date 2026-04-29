# 09 — Lessons learned

What I'd tell past-me, in priority order.

## 1. Get Ethernet before you start

Every flaky-tunnel debugging session, every 502, every "why did Immich just disappear from the internet for 45 seconds" — all of it traces back to WiFi. The Cat 8 cable cost $7. Spend the $7 first. Don't try to solve WiFi instability with software; you cannot.

## 2. exFAT is for sneakernet, ext4 is for servers

If a drive lives in your homelab full-time and never moves, reformat it to ext4 and skip the read-only-mount workaround entirely. The only reason to keep exFAT is portability, and even then you should reconsider — once the homelab is the canonical home for the data, you should be pulling new files *off* portable drives onto ext4, not running services directly off the portable drive.

## 3. The "library on read-only external, working set on ext4" pattern is good even when it's not forced

Even if the drive were ext4, having containers read from a separate volume than they write to is just better hygiene. Backups are simpler. Permissions are clearer. Catastrophic-bug blast radius is smaller. The exFAT constraint accidentally pushed me into a better architecture.

## 4. The two-config-files trap will burn you exactly once

Spend one afternoon trying to figure out why your `cloudflared` ingress edits aren't taking effect, realize you've been editing the wrong file, write down the lesson, never repeat it. The fix is either "always edit `/etc/cloudflared/config.yml`" or `sudo ln -sf ~/.cloudflared/config.yml /etc/cloudflared/config.yml`. Pick one on day one.

## 5. Don't enable Immich's ML container without GPU

On a CPU-only box, Immich ML is the difference between a working homelab and a thermal-throttling brick during indexing. Lose face recognition and semantic search; keep timeline, EXIF, location, and tag-based search; everything you actually use day-to-day still works. If you later add a GPU, re-enable ML — it's one line in compose.

## 6. Tailscale is the answer for anything that touches "fast"

Cloudflare Tunnel is for *public access*, and that's all. Personal devices should use Tailscale. The 100-second edge timeout is real, the routing-through-three-cities is real, and the moment you accept that public/private are different paths with different jobs, the architecture stops fighting you. Mobile apps in particular: point them at the tailnet IP, not the public URL.

## 7. `nofail` in fstab is non-negotiable on headless boxes

Without it, an unplugged drive drops the system into emergency mode at boot and you'll need to plug in a monitor and keyboard to recover. With it, the system boots normally and `/mnt/storage` is just empty until the drive is plugged back in. Cost of `nofail`: zero. Cost of forgetting `nofail`: a trip to the closet with a monitor.

## 8. Use `127.0.0.1`, not `localhost`, in cloudflared configs

Looks like a nit, isn't. `localhost` resolution inside `cloudflared` can hit the IPv6 `::1` and miss IPv4-only services, producing 502s with no useful error. Always use the literal IP.

## 9. Pin versions, don't track `latest`

`IMMICH_VERSION=v2` is fine. `IMMICH_VERSION=release` is a slow-motion landmine — a major version bump can break your compose file or schema, and Docker will helpfully pull it in the middle of the night. Same for `nextcloud:latest` and `jellyfin/jellyfin:latest`. Pin to a specific tag, upgrade deliberately.

## 10. Disable lid-suspend before you close the lid

On a laptop-as-server, `systemctl mask sleep.target` and `HandleLidSwitch=ignore` in `logind.conf` are required setup, not optional. Doing it after-the-fact (after you've already closed the lid and lost contact with the box) means a trip to wherever the laptop lives. Run [`system/disable-sleep.sh`](../system/disable-sleep.sh) once on day one.

## 11. The whole stack is cheaper than people think

Total recurring cost is **$10.46/year for the domain**. Total one-time cost is **$7 for Ethernet** (assuming you already have a laptop and a drive lying around, which is the whole point of "homelab"). Compared to:

- Google One 2TB plan: $99.99/year
- iCloud+ 2TB: $119.88/year
- Dropbox 2TB: $119.88/year

Payback period vs. any of them: **about a month**. After that you own your photos, your files, your media server, and your data.

## 12. Sanitize before you push

Half the public homelab repos on GitHub leak something — tunnel UUIDs, Tailscale IPs, drive UUIDs, real DB passwords in `.env` files committed by accident. Run a grep sweep before every push:

```bash
grep -rE "YOUR-TUNNEL-UUID|100\.(1[0-9]{2})\.|YOUR-DRIVE-UUID" .   # adjust patterns to your real values
grep -r "password" . | grep -v CHANGE_ME | grep -v ".md:"
find . -name "*.json" -o -name "*.pem" -o -name "*.key"
```

If any of those come back with hits, fix before committing.
