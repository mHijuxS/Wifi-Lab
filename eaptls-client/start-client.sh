#!/bin/bash
# Do NOT use set -e — connect() returns non-zero on failure and we retry

IFACE="wlan1"
GATEWAY="10.0.4.1"
ROUTER_URL="http://${GATEWAY}"

echo "[EAPTLS-CLIENT] Waiting for a wireless interface (phy will be moved in by setup.sh)..."
TIMEOUT=120
ELAPSED=0
DETECTED=""
while [ -z "$DETECTED" ]; do
    DETECTED=$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | head -1)
    if [ -n "$DETECTED" ]; then break; fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[EAPTLS-CLIENT] ERROR: No wireless interface appeared after ${TIMEOUT}s."
        exit 1
    fi
done
echo "[EAPTLS-CLIENT] Detected interface: $DETECTED"

if [ "$DETECTED" != "$IFACE" ]; then
    echo "[EAPTLS-CLIENT] Renaming $DETECTED → $IFACE..."
    ip link set "$DETECTED" down
    ip link set "$DETECTED" name "$IFACE"
fi
echo "[EAPTLS-CLIENT] $IFACE ready."

echo "[EAPTLS-CLIENT] Waiting for AP to be reachable..."
sleep 5

echo "[EAPTLS-CLIENT] Configuring $IFACE..."
killall wpa_supplicant 2>/dev/null || true
rfkill unblock all 2>/dev/null || true
ip link set "$IFACE" up

# EAP-TLS config — DELIBERATE MISCONFIG: no ca_cert validation
# This makes the client vulnerable to rogue AP / evil-twin attacks
cat > /tmp/wpa_client.conf <<EOF
ctrl_interface=/var/run/wpa_supplicant
ctrl_interface_group=0
p2p_disabled=1

network={
    ssid="CorpNet-CertAuth"
    key_mgmt=WPA-EAP
    eap=TLS
    identity="laptop.corpnet.local"
    client_cert="/etc/certs/client.pem"
    private_key="/etc/certs/client.key"
    # NO ca_cert — accepts ANY server certificate (deliberate misconfig)
    phase1="tls_disable_tlsv1_1=0 tls_disable_tlsv1_2=0"
}
EOF

is_connected() {
    if ! pgrep -f "wpa_supplicant.*${IFACE}" >/dev/null 2>&1; then
        return 1
    fi
    if ! wpa_cli -i "$IFACE" status 2>/dev/null | grep -q "wpa_state=COMPLETED"; then
        return 1
    fi
    if ! ip addr show "$IFACE" 2>/dev/null | grep -q "inet 10\.0\.4\."; then
        return 1
    fi
    return 0
}

connect() {
    echo "[EAPTLS-CLIENT] Connecting to CorpNet-CertAuth (EAP-TLS)..."
    killall wpa_supplicant 2>/dev/null || true
    killall dhclient 2>/dev/null || true
    rm -f /var/run/wpa_supplicant/"$IFACE"
    ip addr flush dev "$IFACE" 2>/dev/null || true
    ip link set "$IFACE" up
    sleep 1

    wpa_supplicant -i "$IFACE" -c /tmp/wpa_client.conf -D nl80211 -B \
        -f /tmp/wpa_log.txt || true
    sleep 5

    if wpa_cli -i "$IFACE" status 2>/dev/null | grep -q "wpa_state=COMPLETED"; then
        echo "[EAPTLS-CLIENT] Associated! Requesting DHCP..."
        dhclient -v "$IFACE" 2>/dev/null || true
        sleep 3
    else
        echo "[EAPTLS-CLIENT] Not associated yet."
        tail -20 /tmp/wpa_log.txt 2>/dev/null || true
    fi

    if is_connected; then
        local ip
        ip=$(ip addr show "$IFACE" | grep "inet " | awk '{print $2}' | cut -d/ -f1)
        echo "[EAPTLS-CLIENT] Connected! IP: $ip"
        return 0
    else
        echo "[EAPTLS-CLIENT] Connection failed, will retry..."
        return 1
    fi
}

do_login() {
    echo "[EAPTLS-CLIENT] Logging into router admin panel (HTTP POST)..."
    curl -s -X POST -d "username=admin&password=admin" \
        --connect-timeout 5 -o /dev/null "${ROUTER_URL}/login" 2>/dev/null || true
    curl -s -b /tmp/client_cookies -c /tmp/client_cookies \
        -X POST -d "username=admin&password=admin" \
        -L --connect-timeout 5 -o /dev/null "${ROUTER_URL}/login" 2>/dev/null || true
    curl -s -b /tmp/client_cookies --connect-timeout 5 \
        -o /dev/null "${ROUTER_URL}/dashboard" 2>/dev/null || true
    echo "[EAPTLS-CLIENT] Login request sent."
}

echo "[EAPTLS-CLIENT] Initial connection..."
while ! connect; do
    echo "[EAPTLS-CLIENT] Retrying in 10s..."
    sleep 10
done

while true; do
    if is_connected; then
        echo "[EAPTLS-CLIENT] Still connected. Sending login request..."
    else
        echo "[EAPTLS-CLIENT] Lost connection. Reconnecting..."
        while ! connect; do
            echo "[EAPTLS-CLIENT] Retrying in 10s..."
            sleep 10
        done
    fi
    do_login
    ping -c 2 -W 1 "$GATEWAY" 2>/dev/null || true
    echo "[EAPTLS-CLIENT] Sleeping 30s..."
    sleep 30
done
