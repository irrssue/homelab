# 07 — Tailscale

[Tailscale](https://tailscale.com) is a zero-config WireGuard mesh VPN. Install it on every device you want in the network, log in with the same account, and they all get fixed `100.x.x.x` IPs that route directly to each other — over the LAN if you're on the same network, peer-to-peer through NAT if you're not, and through a relay only as a last resort.

In this homelab, Tailscale is the **private path**. Cloudflare Tunnel handles public URLs and friend-shareable links. Tailscale handles "my phone uploading a 6GB video to Immich" and "my MacBook syncing 80GB of footage through the Nextcloud client." It also handles SSH — the homelab doesn't expose port 22 publicly; I SSH to it via its Tailscale IP.

## Install on the homelab

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

The `up` command prints an auth URL. Open it in any browser, log in (Google / Microsoft / GitHub / passkey), and the device joins your tailnet. From then on it auto-reconnects on boot.

Verify:

```bash
tailscale ip -4               # your homelab's tailnet IP, e.g. 100.x.x.x
tailscale status              # all devices in your tailnet
```

## Install on phones / laptops

- **iOS / Android**: Tailscale app from the App Store / Play Store.
- **macOS / Windows**: download from [tailscale.com/download](https://tailscale.com/download).

Sign in with the same account on each. They appear in `tailscale status` immediately.

## Free-tier limits

The free **Personal** plan covers:

- Up to 100 devices in one tailnet
- Unlimited bandwidth
- A single user

That's already more than this homelab needs. If you want to share the tailnet with family, the Personal Plus plan adds users for a few dollars per month.

## Talking to services on the homelab

Once everything's connected, every Docker service is reachable from any tailnet device using the homelab's `100.x.x.x` IP:

| Service     | URL                          |
|-------------|------------------------------|
| Immich      | `http://100.x.x.x:2283`      |
| Nextcloud   | `http://100.x.x.x:8080`      |
| Jellyfin    | `http://100.x.x.x:8096` (loopback-only — see below) |
| SSH         | `ssh youruser@100.x.x.x`     |

For Jellyfin: the compose file binds it to `127.0.0.1:8096` to keep it off the LAN. Tailscale traffic still works because Tailscale's `tailscale0` interface delivers packets that, from the kernel's perspective, look like loopback traffic when destined for `localhost` — but if you bind to `127.0.0.1` strictly, you'll need to either bind to `0.0.0.0` or set up an SSH tunnel for off-host access. The simpler path: bind Jellyfin to `0.0.0.0:8096` if you only ever expose your tailnet to people you trust.

## Bulk uploads — point clients at the tailnet IP, not the public URL

Both Immich and Nextcloud mobile apps let you specify a custom server URL.

- **At home / on cell** (any time you're on Tailscale): set the URL to `http://100.x.x.x:2283` (Immich) or `http://100.x.x.x:8080` (Nextcloud). Uploads go peer-to-peer at full speed, no edge timeout.
- **Away without Tailscale** (rare, since the apps are always-on): the public URL still works for browsing. Uploads will hit the 100-second edge timeout.

The phone app stays on Tailscale 24/7 with no battery impact, so in practice you just always use the tailnet IP and forget the tunnel exists for personal traffic.

## MagicDNS (optional, nice)

In the Tailscale admin panel, enable **MagicDNS**. Now every device gets a name like `homelab.your-tailnet.ts.net` that resolves correctly from anywhere on the tailnet. Beats memorizing IPs:

```bash
ssh youruser@homelab           # if MagicDNS short names are enabled
```

Next: [08 — Troubleshooting](08-troubleshooting.md).
