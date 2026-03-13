#!/bin/bash
# Do NOT use set -e — connect() returns non-zero on failure and we retry

IFACE="wlan1"
GATEWAY="10.0.1.1"
ROUTER_URL="http://${GATEWAY}"

echo "[WEP-CLIENT] Waiting for a wireless interface (phy will be moved in by setup.sh)..."
TIMEOUT=120
ELAPSED=0
DETECTED=""
while [ -z "$DETECTED" ]; do
    DETECTED=$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | head -1)
    if [ -n "$DETECTED" ]; then break; fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[WEP-CLIENT] ERROR: No wireless interface appeared after ${TIMEOUT}s."
        exit 1
    fi
done
echo "[WEP-CLIENT] Detected interface: $DETECTED"

# Rename to wlan1 if needed (to match expected name)
if [ "$DETECTED" != "$IFACE" ]; then
    echo "[WEP-CLIENT] Renaming $DETECTED -> $IFACE..."
    ip link set "$DETECTED" down
    ip link set "$DETECTED" name "$IFACE"
fi
echo "[WEP-CLIENT] $IFACE ready."

echo "[WEP-CLIENT] Waiting for AP to be reachable..."
sleep 5

echo "[WEP-CLIENT] Configuring $IFACE..."

# Unblock rfkill
rfkill unblock all 2>/dev/null || true

ip link set "$IFACE" up

# ----------------------------------------------------------
# is_connected: returns 0 if wlan1 is associated + has an IP
# ----------------------------------------------------------
is_connected() {
    # Check iwconfig for actual AP association (not just configured ESSID)
    if ! iwconfig "$IFACE" 2>/dev/null | grep -q 'Access Point: [0-9A-F]'; then
        return 1
    fi
    if ! ip addr show "$IFACE" 2>/dev/null | grep -q "inet 10\.0\.1\."; then
        return 1
    fi
    return 0
}

# ----------------------------------------------------------
# connect: associate to the WEP AP and get a DHCP lease
# ----------------------------------------------------------
connect() {
    echo "[WEP-CLIENT] Connecting to CorpNet-Legacy (WEP)..."
    killall dhclient 2>/dev/null || true
    ip addr flush dev "$IFACE" 2>/dev/null || true
    ip link set "$IFACE" up
    sleep 1

    # Connect using iwconfig with WEP key
    iwconfig "$IFACE" essid "CorpNet-Legacy" key 3344-5522-11
    sleep 5

    # Check if actually associated (Access Point shows a real BSSID, not Not-Associated)
    if iwconfig "$IFACE" 2>/dev/null | grep -q 'Access Point: [0-9A-F]'; then
        echo "[WEP-CLIENT] Associated! Requesting DHCP..."
        timeout 15 dhclient -v "$IFACE" 2>/dev/null || true
        sleep 3
    else
        echo "[WEP-CLIENT] Not associated yet."
    fi

    if is_connected; then
        local ip
        ip=$(ip addr show "$IFACE" | grep "inet " | awk '{print $2}' | cut -d/ -f1)
        echo "[WEP-CLIENT] Connected! IP: $ip"
        return 0
    else
        echo "[WEP-CLIENT] Connection failed, will retry..."
        return 1
    fi
}

# ----------------------------------------------------------
# do_login: POST admin/admin to the router login page
#           (plaintext HTTP — visible in Wireshark)
# ----------------------------------------------------------
do_login() {
    echo "[WEP-CLIENT] Logging into router admin panel (HTTP POST)..."
    curl -s \
        -X POST \
        -d "username=admin&password=admin" \
        --connect-timeout 5 \
        -o /dev/null \
        "${ROUTER_URL}/login" 2>/dev/null || true

    curl -s \
        -b /tmp/client_cookies \
        -c /tmp/client_cookies \
        -X POST \
        -d "username=admin&password=admin" \
        -L \
        --connect-timeout 5 \
        -o /dev/null \
        "${ROUTER_URL}/login" 2>/dev/null || true

    curl -s \
        -b /tmp/client_cookies \
        --connect-timeout 5 \
        -o /dev/null \
        "${ROUTER_URL}/dashboard" 2>/dev/null || true

    echo "[WEP-CLIENT] Login request sent."
}

# ==========================================================
# Main loop — retry forever (no exit on failure)
# ==========================================================
echo "[WEP-CLIENT] Initial connection..."
while ! connect; do
    echo "[WEP-CLIENT] Retrying in 10s..."
    sleep 10
done

while true; do
    if is_connected; then
        echo "[WEP-CLIENT] Still connected. Sending login request..."
    else
        echo "[WEP-CLIENT] Lost connection (deauthed?). Reconnecting..."
        while ! connect; do
            echo "[WEP-CLIENT] Retrying in 10s..."
            sleep 10
        done
    fi

    do_login

    ping -c 2 -W 1 "$GATEWAY" 2>/dev/null || true

    # Generate ARP traffic for IV accumulation
    arping -c 5 -I "$IFACE" "$GATEWAY" 2>/dev/null || true

    echo "[WEP-CLIENT] Sleeping 10s..."
    sleep 10
done
