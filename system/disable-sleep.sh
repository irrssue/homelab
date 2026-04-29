#!/usr/bin/env bash
# Keep a headless laptop awake when the lid is closed and on AC power.
#
# Why: Ubuntu's default behavior is to suspend on lid-close. For a homelab
# server living on a shelf, that's a 100% downtime trigger. This script:
#   1. Masks the systemd sleep targets so nothing can suspend the system.
#   2. Sets HandleLidSwitch=ignore in logind.conf so closing the lid is a no-op.
#
# Run once with sudo. Reboot or `systemctl restart systemd-logind` to apply.

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run as root: sudo $0" >&2
  exit 1
fi

echo "==> Masking sleep / suspend / hibernate / hybrid-sleep targets..."
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target

echo "==> Patching /etc/systemd/logind.conf..."
LOGIND=/etc/systemd/logind.conf
cp -a "$LOGIND" "${LOGIND}.bak.$(date +%s)"

set_kv() {
  local key=$1 val=$2
  if grep -qE "^#?${key}=" "$LOGIND"; then
    sed -i -E "s|^#?${key}=.*|${key}=${val}|" "$LOGIND"
  else
    echo "${key}=${val}" >> "$LOGIND"
  fi
}

set_kv HandleLidSwitch         ignore
set_kv HandleLidSwitchExternalPower ignore
set_kv HandleLidSwitchDocked   ignore

echo "==> Restarting systemd-logind..."
systemctl restart systemd-logind

echo "Done. Close the lid — the server should keep running."
