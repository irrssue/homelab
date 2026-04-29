# 08 — Troubleshooting

A running log of every problem hit during the build and how it was diagnosed. Most of these took hours the first time and minutes the second time, which is the whole point of writing them down.

## "502 Bad Gateway" on `photos.yourdomain.com`

A 502 from Cloudflare means **the edge reached the tunnel, but the tunnel had no working connection back to origin**. It is *different* from a 524 (origin too slow) and *different* from a 521 (origin refused connection).

### Diagnosis order

```bash
# 1. Are the containers up?
docker ps
# Expected: immich_server, immich_postgres, immich_redis all "healthy"

# 2. Does the service answer locally?
curl -m 5 http://127.0.0.1:2283/api/server/ping
# Expected: {"res":"pong"}

# 3. Is cloudflared running?
sudo systemctl status cloudflared
# Expected: active (running), 4 connections registered

# 4. Is the right config loaded?
sudo cat /etc/cloudflared/config.yml
# Expected: your hostname → 127.0.0.1:2283 mapping

# 5. The smoking gun — recent tunnel logs
sudo journalctl -u cloudflared --since "10 min ago" --no-pager
```

The tunnel logs tell you what the tunnel actually did. Look for:

- `timeout: no recent network activity` — the tunnel's QUIC connections are timing out, usually because the upstream link dropped.
- `failed to accept QUIC stream` — same root cause, different symptom.
- `sendmsg: network is unreachable` — the homelab itself has lost internet.
- `lookup region1.v2.argotunnel.com: i/o timeout` — even DNS isn't resolving; total network failure.

If you see clusters of those errors followed by a recovery and re-registration, you've found a flaky link. The most likely culprit is WiFi.

### The WiFi-as-root-cause story

This was the actual production bug for a week. Sequence:

1. Server was on WiFi (`wlp2s0`), sitting on a shelf 30 feet from the router.
2. Under heavy load (Immich indexing) or random RF interference, the WiFi adapter would drop for 30–45 seconds.
3. All four QUIC tunnel connections timed out simultaneously.
4. Anyone trying to load `photos.yourdomain.com` during that window got a 502.
5. WiFi recovered, tunnel re-registered, and traffic worked again — until the next drop.

Why WiFi is a bad fit for an always-on server:

- Power management on the WiFi driver puts the radio to sleep under low activity.
- The QUIC protocol (UDP) is more sensitive to packet loss than HTTP/2 (TCP).
- Heavy disk I/O competes with WiFi driver interrupts on cheaper laptop hardware.
- Microwaves, neighboring 2.4GHz networks, Bluetooth — any of them can wedge the radio.

### Fix

**Plug in Ethernet.** This is not optional advice; it's the actual fix that ended the problem.

```bash
# After plugging in the cable
ip a                                          # find the new interface, e.g. enp1s0
sudo nmcli device disconnect wlp2s0           # force traffic onto wired
sudo systemctl restart cloudflared            # re-establish the tunnel
sudo systemctl status cloudflared             # verify 4 connections
```

After Ethernet: zero 502s, zero log entries about lost connectivity, weeks of stable uptime.

### Interim fix (if you can't get Ethernet right now)

Add `protocol: http2` to your `cloudflared` config:

```yaml
tunnel: ...
credentials-file: ...
protocol: http2          # forces TCP instead of QUIC
ingress:
  - ...
```

HTTP/2 over TCP recovers from brief packet loss faster than QUIC. It does **not** fix the root cause — WiFi drops still kill the tunnel — it just makes reconnection quicker. Get Ethernet.

## "524 Origin Timeout" on `photos.yourdomain.com`

524 means **the tunnel reached the origin, but the origin took longer than 100 seconds to respond**. This is the Cloudflare free-tier hard limit.

The two times this happens:

1. **During Immich's initial 2TB indexing.** The container is pegging CPU on face recognition and CLIP embedding generation; the HTTP server can't get scheduled. Usually resolves on its own once the scan settles. To speed it up: disable the ML container (see [docs/03](03-immich-setup.md)).
2. **For genuinely slow operations** (uploading huge files over the tunnel). Don't do this — route bulk traffic through [Tailscale](07-tailscale.md).

## Immich container is "unhealthy" but the UI works

The healthcheck timing out under load. Common during indexing. If `curl http://127.0.0.1:2283/api/server/ping` returns `{"res":"pong"}` quickly, the service is fine — Docker just hasn't gotten a response within the healthcheck window.

If it doesn't resolve after indexing settles, check the ML container's CPU usage with `docker stats`. On underpowered hardware, ML can starve the rest of the stack.

## "Operation not permitted" / `chown` errors when starting Immich

You pointed `UPLOAD_LOCATION` at the exFAT drive. exFAT can't store Linux ownership/permissions, so the `chown` Immich runs at startup fails. Move `UPLOAD_LOCATION` back to `./library` (an ext4 path) and mount the exFAT drive as a *separate, read-only* volume. Full reasoning in [docs/02](02-mounting-the-drive.md).

## "Could not find configuration" when installing the cloudflared service

```
Error: cloudflared service install: configuration file could not be found
```

Pass the config path explicitly:

```bash
sudo cloudflared --config /home/youruser/.cloudflared/config.yml service install
```

## Edits to `~/.cloudflared/config.yml` don't take effect

Because the systemd service reads `/etc/cloudflared/config.yml`, **not** the file in your home directory. See the "two-config-files trap" in [docs/06](06-cloudflare-tunnel.md). Edit `/etc/cloudflared/config.yml` (or symlink them) and `sudo systemctl restart cloudflared`.

## Nextcloud says "Access through untrusted domain"

Add your subdomain to `NEXTCLOUD_TRUSTED_DOMAINS` in the compose file and `docker compose up -d` to re-create the container. Or, edit `/var/www/html/config/config.php` inside the running container and add the domain to the `trusted_domains` array there.

## Server suspends when the laptop lid closes

By default, `systemd-logind` suspends Ubuntu on lid-close. For a headless server this is a 100% downtime trigger. Run [`system/disable-sleep.sh`](../system/disable-sleep.sh) once with sudo — it masks the sleep targets and sets `HandleLidSwitch=ignore` in `logind.conf`.

## "lookup ssh.yourdomain.com: no such host" from a CI runner

Hit during the GitHub Actions deploy setup. Check, in order:

1. Did you create the DNS route? `cloudflared tunnel route dns homelab ssh.yourdomain.com`
2. Did you add the SSH ingress rule to `/etc/cloudflared/config.yml`? Something like:
   ```yaml
   - hostname: ssh.yourdomain.com
     service: ssh://localhost:22
   ```
3. Did you restart cloudflared after editing? `sudo systemctl restart cloudflared`
4. Does the runner's `~/.ssh/config` use `cloudflared access ssh --hostname %h` as a `ProxyCommand`?

Next: [09 — Lessons learned](09-lessons-learned.md).
