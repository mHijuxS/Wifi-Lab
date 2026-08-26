#!/bin/bash
# Do NOT use set -e — connect() returns non-zero on failure and we retry

IFACE="wlan1"
GATEWAY="10.0.6.1"
ROUTER_URL="http://${GATEWAY}"

echo "[OWE-CLIENT] Waiting for a wireless interface (phy will be moved in by setup.sh)..."
TIMEOUT=120
ELAPSED=0
DETECTED=""
while [ -z "$DETECTED" ]; do
    DETECTED=$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | head -1)
    if [ -n "$DETECTED" ]; then break; fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[OWE-CLIENT] ERROR: No wireless interface appeared after ${TIMEOUT}s."
        exit 1
    fi
done
echo "[OWE-CLIENT] Detected interface: $DETECTED"

# Rename to wlan1 if needed
if [ "$DETECTED" != "$IFACE" ]; then
    echo "[OWE-CLIENT] Renaming $DETECTED → $IFACE..."
    ip link set "$DETECTED" down
    ip link set "$DETECTED" name "$IFACE"
fi
echo "[OWE-CLIENT] $IFACE ready."

echo "[OWE-CLIENT] Waiting for AP to be reachable..."
sleep 5

echo "[OWE-CLIENT] Configuring $IFACE..."

# Kill any existing wpa_supplicant on this interface
killall wpa_supplicant 2>/dev/null || true

# Unblock rfkill
rfkill unblock all 2>/dev/null || true

ip link set "$IFACE" up

# Create wpa_supplicant config — OWE transition mode client
# Connects to the open BSS, negotiates OWE automatically
cat > /tmp/wpa_client.conf <<EOF
ctrl_interface=/var/run/wpa_supplicant
ctrl_interface_group=0
p2p_disabled=1

network={
    ssid="CorpNet-Guest"
    key_mgmt=OWE
    ieee80211w=2
    proto=RSN
    pairwise=CCMP
}
EOF

# ----------------------------------------------------------
# is_connected: returns 0 if wlan1 is associated + has an IP
# ----------------------------------------------------------
is_connected() {
    if ! pgrep -f "wpa_supplicant.*${IFACE}" >/dev/null 2>&1; then
        return 1
    fi
    if ! wpa_cli -i "$IFACE" status 2>/dev/null | grep -q "wpa_state=COMPLETED"; then
        return 1
    fi
    if ! ip addr show "$IFACE" 2>/dev/null | grep -q "inet 10\.0\.6\."; then
        return 1
    fi
    return 0
}

# ----------------------------------------------------------
# connect: associate to the AP and get a DHCP lease
# ----------------------------------------------------------
connect() {
    echo "[OWE-CLIENT] Connecting to CorpNet-Guest (OWE)..."
    killall wpa_supplicant 2>/dev/null || true
    killall dhclient 2>/dev/null || true
    ip addr flush dev "$IFACE" 2>/dev/null || true
    ip link set "$IFACE" up
    sleep 1

    wpa_supplicant -i "$IFACE" -c /tmp/wpa_client.conf -D nl80211 -B \
        -f /tmp/wpa_log.txt || true
    sleep 5

    if wpa_cli -i "$IFACE" status 2>/dev/null | grep -q "wpa_state=COMPLETED"; then
        echo "[OWE-CLIENT] Associated! Requesting DHCP..."
        dhclient -v "$IFACE" 2>/dev/null || true
        sleep 3
    else
        echo "[OWE-CLIENT] Not associated yet."
        echo "[OWE-CLIENT] wpa_supplicant log:"
        tail -20 /tmp/wpa_log.txt 2>/dev/null || true
    fi

    if is_connected; then
        local ip
        ip=$(ip addr show "$IFACE" | grep "inet " | awk '{print $2}' | cut -d/ -f1)
        echo "[OWE-CLIENT] Connected! IP: $ip"
        return 0
    else
        echo "[OWE-CLIENT] Connection failed, will retry..."
        return 1
    fi
}

# ----------------------------------------------------------
# do_login: POST admin/admin to the router login page
# ----------------------------------------------------------
do_login() {
    echo "[OWE-CLIENT] Logging into router admin panel (HTTP POST)..."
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

    echo "[OWE-CLIENT] Login request sent."
}

# ==========================================================
# Main loop — retry forever (no exit on failure)
# ==========================================================
echo "[OWE-CLIENT] Initial connection..."
while ! connect; do
    echo "[OWE-CLIENT] Retrying in 10s..."
    sleep 10
done

while true; do
    if is_connected; then
        echo "[OWE-CLIENT] Still connected. Sending login request..."
    else
        echo "[OWE-CLIENT] Lost connection (deauthed?). Reconnecting..."
        while ! connect; do
            echo "[OWE-CLIENT] Retrying in 10s..."
            sleep 10
        done
    fi

    do_login

    ping -c 2 -W 1 "$GATEWAY" 2>/dev/null || true

    echo "[OWE-CLIENT] Sleeping 30s..."
    sleep 30
done
