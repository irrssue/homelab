# 06 — Cloudflare Tunnel

[Cloudflare Tunnel](https://www.cloudflare.com/products/tunnel/) (the daemon is `cloudflared`) gives you public HTTPS URLs for services on your homelab without opening any ports on your router and without exposing your home IP. It's free for personal use, supports custom domains, and the install on Linux is two commands.

## How it works

`cloudflared` runs on the homelab as a systemd service. It opens an outbound, long-lived QUIC connection to the nearest Cloudflare edge POP. When someone visits `photos.yourdomain.com`:

1. DNS resolves to a Cloudflare edge IP (via a CNAME record pointing at the tunnel UUID).
2. Cloudflare terminates TLS at the edge.
3. The request gets forwarded down the QUIC connection that `cloudflared` already opened.
4. `cloudflared` looks at the `Host:` header, matches it against the `ingress:` rules in `config.yml`, and proxies to the matching local port.

No inbound ports. No port forwarding. No public IP. The only traffic going *into* the homelab from the internet is Cloudflare-to-cloudflared on a connection the homelab itself opened.

## Install

Grab the latest `.deb` from [github.com/cloudflare/cloudflared/releases](https://github.com/cloudflare/cloudflared/releases):

```bash
curl -L -o cloudflared.deb https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb
sudo dpkg -i cloudflared.deb
cloudflared --version
```

## Authenticate

```bash
cloudflared tunnel login
```

This opens a Cloudflare login page in a browser. After you authenticate and pick which zone (= domain) the tunnel can manage, it drops a certificate at `~/.cloudflared/cert.pem`. **Treat this file as a secret** — it's a long-lived API credential for that zone. The repo's `.gitignore` blocks it.

## Create the tunnel

```bash
cloudflared tunnel create homelab
```

Output looks like:

```
Created tunnel homelab with id a1b2c3d4-e5f6-7890-abcd-ef1234567890
```

Two things just happened:

1. A tunnel was registered with Cloudflare under that UUID.
2. A credentials file was written to `~/.cloudflared/<UUID>.json`. **Also a secret** — also `.gitignore`'d.

Save the UUID, you'll need it.

## Write the config

The config file is YAML. Start at `~/.cloudflared/config.yml`:

```yaml
tunnel: a1b2c3d4-e5f6-7890-abcd-ef1234567890
credentials-file: /home/youruser/.cloudflared/a1b2c3d4-e5f6-7890-abcd-ef1234567890.json

ingress:
  - hostname: tv.yourdomain.com
    service: http://127.0.0.1:8096
    originRequest: { noTLSVerify: true, connectTimeout: 120s }
  - hostname: photos.yourdomain.com
    service: http://127.0.0.1:2283
    originRequest: { noTLSVerify: true, connectTimeout: 120s }
  - hostname: drive.yourdomain.com
    service: http://127.0.0.1:8080
    originRequest: { noTLSVerify: true, connectTimeout: 120s }
  - service: http_status:404
```

A few details:

- **`127.0.0.1`, not `localhost`.** `cloudflared` resolves `localhost` differently in some environments (it can hit the IPv6 `::1` and miss IPv4-only services). Always use the literal IP.
- **`originRequest.noTLSVerify: true`** — the upstream services are plain HTTP on loopback. Without this, `cloudflared` sometimes still does TLS validation and fails.
- **`connectTimeout: 120s`** — Immich's first request after a cold start can take >30s while it warms the database. Default timeout is shorter and produces 502s.
- **`http_status:404` catch-all** — any hostname not in your list gets a clean 404 instead of cloudflared's default landing page leaking the tunnel ID.

The full sanitized version is at [`cloudflared/config.yml.example`](../cloudflared/config.yml.example).

## Create DNS records

For each hostname:

```bash
cloudflared tunnel route dns homelab photos.yourdomain.com
cloudflared tunnel route dns homelab drive.yourdomain.com
cloudflared tunnel route dns homelab tv.yourdomain.com
```

Each command creates a CNAME on Cloudflare DNS pointing the subdomain at `<tunnel-uuid>.cfargotunnel.com`. If a route command times out (it occasionally does on flaky upstream connections), add the CNAME manually in the Cloudflare dashboard — same effect.

## Run as a system service — and the two-config-files trap

This is the single biggest gotcha in the whole stack. Read carefully.

```bash
sudo cloudflared --config /home/youruser/.cloudflared/config.yml service install
```

The `--config` flag tells the install to **copy** your config to `/etc/cloudflared/config.yml`, where the systemd unit will read it. The unit *does not* read `~/.cloudflared/config.yml`. After install:

- `~/.cloudflared/config.yml` — the file you edit when running interactively (`cloudflared tunnel run`).
- `/etc/cloudflared/config.yml` — the file the systemd service actually reads.

These are **two separate files**. Editing one doesn't change the other.

Pick one of these strategies:

1. **Always edit `/etc/cloudflared/config.yml`** — it's the one the service reads, so this is the path of least surprise. Requires `sudo` for every edit.
2. **Symlink them** — `sudo ln -sf ~/.cloudflared/config.yml /etc/cloudflared/config.yml`. Now there's one source of truth. The downside: if you blow away the home file, the symlink dangles.

Pick a strategy and stick to it. Every "I changed the config and it didn't pick up" debugging session is a forgotten edit on the wrong file.

After any config change:

```bash
sudo systemctl restart cloudflared
sudo systemctl status cloudflared        # should show 4 connections registered
sudo journalctl -u cloudflared -f        # tail the logs to verify
```

Healthy logs look like:

```
INF Registered tunnel connection connIndex=0 ...
INF Registered tunnel connection connIndex=1 ...
INF Registered tunnel connection connIndex=2 ...
INF Registered tunnel connection connIndex=3 ...
```

Four connections to four different edge POPs is the normal, fully-redundant state.

## Edge timeout

Free-tier Cloudflare has a hard **100-second edge timeout** on any single HTTP request. That means:

- ✅ Browsing photo thumbnails — fine.
- ✅ Streaming a video to Jellyfin — fine (the connection is long-lived; the *request* stays under 100s).
- ❌ Uploading a 4GB file to Nextcloud over the tunnel — fails at 100s with a 524.

For bulk uploads, route through Tailscale instead. The tunnel is for browsing and sharing.

Next: [07 — Tailscale](07-tailscale.md).
