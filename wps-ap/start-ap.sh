#!/bin/bash
set -e

echo "[WPS-AP] Waiting for a wireless interface (phy will be moved in by setup.sh)..."
TIMEOUT=120
ELAPSED=0
IFACE=""
while [ -z "$IFACE" ]; do
    # Find any wlan interface that appeared
    IFACE=$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | head -1)
    if [ -n "$IFACE" ]; then break; fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[WPS-AP] ERROR: No wireless interface appeared after ${TIMEOUT}s."
        exit 1
    fi
done
echo "[WPS-AP] Detected interface: $IFACE"

# Rename to wlan0 if needed (hostapd.conf expects wlan0)
if [ "$IFACE" != "wlan0" ]; then
    echo "[WPS-AP] Renaming $IFACE -> wlan0..."
    ip link set "$IFACE" down
    ip link set "$IFACE" name wlan0
    ip link set wlan0 up
fi

echo "[WPS-AP] Configuring wlan0 as Access Point..."

# Unblock rfkill
rfkill unblock all 2>/dev/null || true

# Kill anything that might interfere
killall wpa_supplicant 2>/dev/null || true
killall dnsmasq 2>/dev/null || true
killall hostapd 2>/dev/null || true

# Bring up the AP interface
ip link set wlan0 up
ip addr flush dev wlan0
ip addr add 10.0.2.1/24 dev wlan0

echo "[WPS-AP] Starting dnsmasq (DHCP + DNS)..."
dnsmasq -C /etc/dnsmasq.conf --no-daemon &
DNSMASQ_PID=$!
sleep 1

echo "[WPS-AP] Starting hostapd..."
echo "[WPS-AP] SSID: CorpNet-IoT | WPA2-PSK+WPS | Channel 9"
hostapd -d /etc/hostapd/hostapd.conf &
HOSTAPD_PID=$!

# Enable IP forwarding within this namespace
sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

# Trap to clean up
trap "kill $HOSTAPD_PID $DNSMASQ_PID 2>/dev/null; exit" SIGTERM SIGINT

echo "[WPS-AP] Access Point is running."
wait
