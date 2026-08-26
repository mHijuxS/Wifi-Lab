#!/bin/bash
set -e

echo "[OWE-AP] Waiting for a wireless interface (phy will be moved in by setup.sh)..."
TIMEOUT=120
ELAPSED=0
IFACE=""
while [ -z "$IFACE" ]; do
    IFACE=$(iw dev 2>/dev/null | awk '/Interface/{print $2}' | head -1)
    if [ -n "$IFACE" ]; then break; fi
    sleep 1
    ELAPSED=$((ELAPSED + 1))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo "[OWE-AP] ERROR: No wireless interface appeared after ${TIMEOUT}s."
        exit 1
    fi
done
echo "[OWE-AP] Detected interface: $IFACE"

# Rename to wlan0 if needed (hostapd.conf expects wlan0)
if [ "$IFACE" != "wlan0" ]; then
    echo "[OWE-AP] Renaming $IFACE → wlan0..."
    ip link set "$IFACE" down
    ip link set "$IFACE" name wlan0
    ip link set wlan0 up
fi

echo "[OWE-AP] Configuring wlan0 as Access Point..."

# Unblock rfkill
rfkill unblock all 2>/dev/null || true

# Kill anything that might interfere
killall wpa_supplicant 2>/dev/null || true
killall dnsmasq 2>/dev/null || true
killall hostapd 2>/dev/null || true

# Bring up the AP interface
ip link set wlan0 up
ip addr flush dev wlan0
ip addr add 10.0.6.1/24 dev wlan0

echo "[OWE-AP] Starting hostapd (OWE + Open dual-BSS)..."
echo "[OWE-AP] SSID: CorpNet-Guest | OWE Transition Mode | Channel 7"
hostapd /etc/hostapd/hostapd.conf &
HOSTAPD_PID=$!
sleep 2

# Assign IP to the secondary BSS interface created by hostapd
if ip link show wlan0_1 >/dev/null 2>&1; then
    ip addr add 10.0.6.1/24 dev wlan0_1 2>/dev/null || true
    echo "[OWE-AP] Secondary BSS (wlan0_1) configured."
else
    echo "[OWE-AP] WARNING: wlan0_1 not found — dual-BSS may not be supported."
fi

echo "[OWE-AP] Starting dnsmasq (DHCP + DNS)..."
dnsmasq -C /etc/dnsmasq.conf --no-daemon &
DNSMASQ_PID=$!

# Enable IP forwarding within this namespace
sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

# Trap to clean up
trap "kill $HOSTAPD_PID $DNSMASQ_PID 2>/dev/null; exit" SIGTERM SIGINT

echo "[OWE-AP] Access Point is running."
wait
