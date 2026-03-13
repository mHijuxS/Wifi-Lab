#!/bin/bash
# Do NOT use set -e — connect() returns non-zero on failure and we retry

IFACE="wlan1"
GATEWAY="10.0.3.1"
ROUTER_URL="http://${GATEWAY}"

echo "[ENTERPRISE-CLIENT] Waiting for a wireless interface (phy will be moved in by setup.sh)..."
TIMEOUT=120
ELAPSED=0
DETECTED=""
while [ -z "$DETECTED" ]; do
    DETECTED=$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | head -1)
    if [ -n "$DETECTED" ]; then break; fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[ENTERPRISE-CLIENT] ERROR: No wireless interface appeared after ${TIMEOUT}s."
        exit 1
    fi
done
echo "[ENTERPRISE-CLIENT] Detected interface: $DETECTED"

if [ "$DETECTED" != "$IFACE" ]; then
    echo "[ENTERPRISE-CLIENT] Renaming $DETECTED → $IFACE..."
    ip link set "$DETECTED" down
    ip link set "$DETECTED" name "$IFACE"
fi
echo "[ENTERPRISE-CLIENT] $IFACE ready."

echo "[ENTERPRISE-CLIENT] Waiting for AP to be reachable..."
sleep 5

echo "[ENTERPRISE-CLIENT] Configuring $IFACE..."
killall wpa_supplicant 2>/dev/null || true
rfkill unblock all 2>/dev/null || true
ip link set "$IFACE" up

# PEAP/MSCHAPv2 config
# DELIBERATE MISCONFIGURATION:
#   1. No ca_cert — accepts ANY server certificate (enables evil-twin)
#   2. phase2 accepts MSCHAPV2 and GTC (enables EAP downgrade to get plaintext creds)
cat > /tmp/wpa_client.conf <<EOF
ctrl_interface=/var/run/wpa_supplicant
ctrl_interface_group=0
p2p_disabled=1


network={
    ssid="CorpNet-Secure"
    key_mgmt=WPA-EAP
    eap=PEAP
    identity="CORP\\jsmith"
    password="Welcome1"
    phase1="peaplabel=0"
    phase2="auth=MSCHAPV2 auth=GTC"
    # NO ca_cert — accepts ANY server certificate (deliberate misconfig)
}
EOF

is_connected() {
    if ! pgrep -f "wpa_supplicant.*${IFACE}" >/dev/null 2>&1; then
        return 1
    fi
    if ! wpa_cli -i "$IFACE" status 2>/dev/null | grep -q "wpa_state=COMPLETED"; then
        return 1
    fi
    if ! ip addr show "$IFACE" 2>/dev/null | grep -q "inet 10\.0\.3\."; then
        return 1
    fi
    return 0
}

connect() {
    echo "[ENTERPRISE-CLIENT] Connecting to CorpNet-Secure (PEAP/MSCHAPv2)..."
    killall wpa_supplicant 2>/dev/null || true
    killall dhclient 2>/dev/null || true
    rm -f /var/run/wpa_supplicant/"$IFACE"
    ip addr flush dev "$IFACE" 2>/dev/null || true
    ip link set "$IFACE" up
    sleep 1

    wpa_supplicant -i "$IFACE" -c /tmp/wpa_client.conf -D nl80211 -B \
        -f /tmp/wpa_log.txt || true
    sleep 8

    if wpa_cli -i "$IFACE" status 2>/dev/null | grep -q "wpa_state=COMPLETED"; then
        echo "[ENTERPRISE-CLIENT] Associated! Requesting DHCP..."
        dhclient -v "$IFACE" 2>/dev/null || true
        sleep 3
    else
        echo "[ENTERPRISE-CLIENT] Not associated yet."
        tail -20 /tmp/wpa_log.txt 2>/dev/null || true
    fi

    if is_connected; then
        local ip
        ip=$(ip addr show "$IFACE" | grep "inet " | awk '{print $2}' | cut -d/ -f1)
        echo "[ENTERPRISE-CLIENT] Connected! IP: $ip"
        return 0
    else
        echo "[ENTERPRISE-CLIENT] Connection failed, will retry..."
        return 1
    fi
}

do_login() {
    echo "[ENTERPRISE-CLIENT] Logging into router admin panel (HTTP POST)..."
    curl -s -X POST -d "username=admin&password=admin" \
        --connect-timeout 5 -o /dev/null "${ROUTER_URL}/login" 2>/dev/null || true
    curl -s -b /tmp/client_cookies -c /tmp/client_cookies \
        -X POST -d "username=admin&password=admin" \
        -L --connect-timeout 5 -o /dev/null "${ROUTER_URL}/login" 2>/dev/null || true
    curl -s -b /tmp/client_cookies --connect-timeout 5 \
        -o /dev/null "${ROUTER_URL}/dashboard" 2>/dev/null || true
    echo "[ENTERPRISE-CLIENT] Login request sent."
}

echo "[ENTERPRISE-CLIENT] Initial connection..."
while ! connect; do
    echo "[ENTERPRISE-CLIENT] Retrying in 10s..."
    sleep 10
done

while true; do
    if is_connected; then
        echo "[ENTERPRISE-CLIENT] Still connected. Sending login request..."
    else
        echo "[ENTERPRISE-CLIENT] Lost connection (deauthed?). Reconnecting..."
        while ! connect; do
            echo "[ENTERPRISE-CLIENT] Retrying in 10s..."
            sleep 10
        done
    fi
    do_login
    ping -c 2 -W 1 "$GATEWAY" 2>/dev/null || true

    echo "[ENTERPRISE-CLIENT] Sleeping 30s..."
    sleep 30
done
