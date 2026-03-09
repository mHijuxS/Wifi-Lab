#!/bin/bash
# Rename whatever wlan interfaces we received to wlan1–wlan9
# so they always match the cheatsheet regardless of phy numbering.

echo "[*] Waiting for wireless interfaces..."
TIMEOUT=120
ELAPSED=0
while [ "$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | wc -l)" -lt 1 ]; do
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[!] No wireless interfaces appeared after ${TIMEOUT}s."
        exec /bin/bash
    fi
done
# Give a moment for all interfaces to appear
sleep 2

# Collect all wlan interfaces sorted numerically
IFACES=($(iw dev 2>/dev/null | awk '/Interface/{print $2}' | sort -t'n' -k2 -n))
echo "[*] Found ${#IFACES[@]} interfaces: ${IFACES[*]}"

# Rename to wlan1, wlan2, ..., wlan9
TARGET=1
for iface in "${IFACES[@]}"; do
    WANT="wlan${TARGET}"
    if [ "$iface" != "$WANT" ]; then
        ip link set "$iface" down 2>/dev/null
        ip link set "$iface" name "$WANT" 2>/dev/null && \
            echo "[+] Renamed $iface → $WANT" || \
            echo "[!] Failed to rename $iface → $WANT"
    else
        echo "[+] $iface already correct"
    fi
    TARGET=$((TARGET + 1))
done

echo "[*] Interfaces ready:"
iw dev 2>/dev/null | grep Interface
echo ""

exec /bin/bash
