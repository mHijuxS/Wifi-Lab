#!/bin/bash
set -e

echo "[EAPTLS-AP] Waiting for a wireless interface (phy will be moved in by setup.sh)..."
TIMEOUT=120
ELAPSED=0
IFACE=""
while [ -z "$IFACE" ]; do
    IFACE=$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | head -1)
    if [ -n "$IFACE" ]; then break; fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[EAPTLS-AP] ERROR: No wireless interface appeared after ${TIMEOUT}s."
        exit 1
    fi
done
echo "[EAPTLS-AP] Detected interface: $IFACE"

if [ "$IFACE" != "wlan0" ]; then
    echo "[EAPTLS-AP] Renaming $IFACE -> wlan0..."
    ip link set "$IFACE" down
    ip link set "$IFACE" name wlan0
    ip link set wlan0 up
fi

echo "[EAPTLS-AP] Configuring wlan0 as Access Point..."

# Copy client certs to shared volume (build-time certs don't persist in Docker volumes)
if [ -d /shared-certs ] && [ ! -f /shared-certs/client.pem ]; then
    echo "[EAPTLS-AP] Generating client certificates for shared volume..."
    CERT_DIR="/etc/freeradius/3.0/certs"
    openssl req -new -keyout /shared-certs/client.key -out /shared-certs/client.csr \
        -nodes -subj "/C=US/ST=Corp/L=Corp/O=CorpNet/CN=laptop.corpnet.local" 2>/dev/null
    openssl x509 -req -in /shared-certs/client.csr -CA "$CERT_DIR/ca.pem" \
        -CAkey "$CERT_DIR/ca.key" -CAcreateserial -out /shared-certs/client.pem -days 3650 2>/dev/null
    cp "$CERT_DIR/ca.pem" /shared-certs/ca.pem
    rm -f /shared-certs/client.csr
    echo "[EAPTLS-AP] Client certs exported to /shared-certs/"
fi

rfkill unblock all 2>/dev/null || true
killall wpa_supplicant 2>/dev/null || true
killall dnsmasq 2>/dev/null || true
killall hostapd 2>/dev/null || true
killall freeradius 2>/dev/null || true

ip link set wlan0 up
ip addr flush dev wlan0
ip addr add 10.0.4.1/24 dev wlan0

echo "[EAPTLS-AP] Starting FreeRADIUS..."
freeradius -X > /var/log/freeradius.log 2>&1 &
RADIUS_PID=$!
sleep 3

echo "[EAPTLS-AP] Starting dnsmasq (DHCP + DNS)..."
dnsmasq -C /etc/dnsmasq.conf --no-daemon &
DNSMASQ_PID=$!
sleep 1

echo "[EAPTLS-AP] Starting hostapd..."
echo "[EAPTLS-AP] SSID: CorpNet-CertAuth | WPA-EAP (TLS) | Channel 1"
hostapd /etc/hostapd/hostapd.conf &
HOSTAPD_PID=$!

sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

trap "kill $HOSTAPD_PID $DNSMASQ_PID $RADIUS_PID 2>/dev/null; exit" SIGTERM SIGINT

echo "[EAPTLS-AP] Access Point is running."
wait
