#!/bin/bash
# Stop the lab and clean up
set -e

echo "[*] Stopping WiFi lab..."

cd "$(dirname "$0")"

if command -v docker compose &>/dev/null; then
    docker compose down --remove-orphans
else
    docker-compose down --remove-orphans
fi

echo "[*] Removing mac80211_hwsim module..."
rmmod mac80211_hwsim 2>/dev/null || true

# Verify cleanup
REMAINING=$(iw dev 2>/dev/null | grep -c "Interface wlan" || true)
echo "[+] Lab torn down. Remaining virtual interfaces: $REMAINING"
