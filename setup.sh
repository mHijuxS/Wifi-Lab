#!/bin/bash
# =============================================================
# WiFi Hacking Lab — Namespace-Isolated Setup
# =============================================================
# This script:
#   1. Loads mac80211_hwsim on the host (kernel module — unavoidable)
#   2. Starts containers (each with its OWN network namespace)
#   3. Moves phy devices INTO container namespaces
#   4. Your host network stays completely untouched
#   5. Drops you into the attacker shell
# =============================================================
set -e

VERBOSE=0
if [ "$1" = "-v" ] || [ "$1" = "--verbose" ]; then
    VERBOSE=1
fi

log_verbose() {
    [ "$VERBOSE" -eq 1 ] && echo -e "$@" || true
}

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════╗"
echo "║     WiFi Hacking Lab — Setup Script      ║"
echo "╚══════════════════════════════════════════╝"
echo -e "${NC}"

# --- Check root ---
if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}[!] This script must be run as root (sudo).${NC}"
    exit 1
fi

# --- Check Docker ---
if ! command -v docker &>/dev/null; then
    echo -e "${RED}[!] Docker is not installed.${NC}"
    exit 1
fi

if command -v docker compose &>/dev/null; then
    COMPOSE="docker compose"
elif command -v docker-compose &>/dev/null; then
    COMPOSE="docker-compose"
else
    echo -e "${RED}[!] Docker Compose is not installed.${NC}"
    exit 1
fi

# --- Check kernel module ---
log_verbose "${YELLOW}[1/5] Checking mac80211_hwsim kernel module...${NC}"
if ! modinfo mac80211_hwsim &>/dev/null; then
    echo -e "${RED}[!] mac80211_hwsim module not available.${NC}"
    echo "    Arch: usually built-in. Try: sudo modprobe mac80211_hwsim"
    echo "    Ubuntu/Debian: sudo apt install linux-modules-extra-\$(uname -r)"
    exit 1
fi
log_verbose "${GREEN}  [+] Module available.${NC}"

# --- Snapshot existing phys before loading hwsim ---
log_verbose "${YELLOW}[2/5] Loading mac80211_hwsim with 23 virtual radios...${NC}"
rmmod mac80211_hwsim 2>/dev/null || true
sleep 1

# Record which phys exist BEFORE loading hwsim (these are real hardware)
EXISTING_PHYS=$(ls /sys/class/ieee80211/ 2>/dev/null | sort -V)
log_verbose "  Existing hardware phys: ${EXISTING_PHYS:-none}"

modprobe mac80211_hwsim radios=23
sleep 2

# Discover which phys are NEW (hwsim-created)
ALL_PHYS=$(ls /sys/class/ieee80211/ 2>/dev/null | sort -V)
HWSIM_PHYS=()
for phy in $ALL_PHYS; do
    if ! echo "$EXISTING_PHYS" | grep -qw "$phy"; then
        HWSIM_PHYS+=("$phy")
    fi
done

log_verbose "${GREEN}  [+] Created ${#HWSIM_PHYS[@]} virtual radios: ${HWSIM_PHYS[*]}${NC}"
if [ "${#HWSIM_PHYS[@]}" -lt 23 ]; then
    echo -e "${RED}[!] Expected 23 hwsim phys, got ${#HWSIM_PHYS[@]}.${NC}"
    exit 1
fi

rfkill unblock all 2>/dev/null || true

# Assign roles:
# phy0  → WPA2 AP
# phy1  → WPA2 Client
# phy2  → WEP AP
# phy3  → WEP Client
# phy4  → WPS AP
# phy5  → Enterprise AP
# phy6  → Enterprise Client
# phy7  → EAP-TLS AP
# phy8  → EAP-TLS Client
# phy9  → SAE AP
# phy10 → SAE Client
# phy11 → OWE AP
# phy12 → OWE Client
# phy13-22 → Attacker (10 interfaces)
PHY_AP="${HWSIM_PHYS[0]}"
PHY_CLIENT="${HWSIM_PHYS[1]}"
PHY_WEP_AP="${HWSIM_PHYS[2]}"
PHY_WEP_CLIENT="${HWSIM_PHYS[3]}"
PHY_WPS_AP="${HWSIM_PHYS[4]}"
PHY_ENTERPRISE_AP="${HWSIM_PHYS[5]}"
PHY_ENTERPRISE_CLIENT="${HWSIM_PHYS[6]}"
PHY_EAPTLS_AP="${HWSIM_PHYS[7]}"
PHY_EAPTLS_CLIENT="${HWSIM_PHYS[8]}"
PHY_SAE_AP="${HWSIM_PHYS[9]}"
PHY_SAE_CLIENT="${HWSIM_PHYS[10]}"
PHY_OWE_AP="${HWSIM_PHYS[11]}"
PHY_OWE_CLIENT="${HWSIM_PHYS[12]}"
PHYS_ATTACKER=("${HWSIM_PHYS[@]:13}")
log_verbose "  WPA2 AP phy:           $PHY_AP"
log_verbose "  WPA2 Client phy:       $PHY_CLIENT"
log_verbose "  WEP AP phy:            $PHY_WEP_AP"
log_verbose "  WEP Client phy:        $PHY_WEP_CLIENT"
log_verbose "  WPS AP phy:            $PHY_WPS_AP"
log_verbose "  Enterprise AP phy:     $PHY_ENTERPRISE_AP"
log_verbose "  Enterprise Client phy: $PHY_ENTERPRISE_CLIENT"
log_verbose "  EAP-TLS AP phy:        $PHY_EAPTLS_AP"
log_verbose "  EAP-TLS Client phy:    $PHY_EAPTLS_CLIENT"
log_verbose "  SAE AP phy:            $PHY_SAE_AP"
log_verbose "  SAE Client phy:        $PHY_SAE_CLIENT"
log_verbose "  OWE AP phy:            $PHY_OWE_AP"
log_verbose "  OWE Client phy:        $PHY_OWE_CLIENT"
log_verbose "  Attacker phys:         ${PHYS_ATTACKER[*]}"

# --- Create loot directory ---
mkdir -p "$(dirname "$0")/loot"

# --- Build and start containers in stages ---
# We must start APs and attacker FIRST (no dependencies), move phys in,
# THEN start clients and router-webs (which depend on APs being healthy).
echo -e "${YELLOW}[1/4] Building containers...${NC}"
cd "$(dirname "$0")"
if ! $COMPOSE build > /dev/null; then
    echo -e "${RED}[!] Build failed. Run '$COMPOSE build' to see errors.${NC}"
    exit 1
fi
echo -e "${GREEN}  [+] Build complete.${NC}"

echo -e "${YELLOW}[2/4] Starting containers and moving phy devices...${NC}"

# Stage 1: Start all APs and attacker (no deps, no healthcheck blocking)
$COMPOSE up -d --no-deps ap wep-ap wps-ap enterprise-ap eaptls-ap sae-ap owe-ap attacker > /dev/null 2>&1
sleep 3

# Get container PIDs
AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-ap)
WEP_AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-wep-ap)
WPS_AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-wps-ap)
ENTERPRISE_AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-enterprise-ap)
EAPTLS_AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-eaptls-ap)
SAE_AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-sae-ap)
OWE_AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-owe-ap)
ATTACKER_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-attacker)

for name_pid in "AP:$AP_PID" "WEP AP:$WEP_AP_PID" "WPS AP:$WPS_AP_PID" \
                "Enterprise AP:$ENTERPRISE_AP_PID" "EAP-TLS AP:$EAPTLS_AP_PID" \
                "SAE AP:$SAE_AP_PID" "OWE AP:$OWE_AP_PID" \
                "Attacker:$ATTACKER_PID"; do
    name="${name_pid%%:*}"
    pid="${name_pid##*:}"
    if [ -z "$pid" ] || [ "$pid" = "0" ]; then
        echo -e "${RED}[!] $name container is not running.${NC}"
        exit 1
    fi
    log_verbose "  $name PID: $pid"
done

# Move AP phys into AP containers
log_verbose "  Moving $PHY_AP → AP (PID $AP_PID)..."
iw phy "$PHY_AP" set netns "$AP_PID"

log_verbose "  Moving $PHY_WEP_AP → WEP AP (PID $WEP_AP_PID)..."
iw phy "$PHY_WEP_AP" set netns "$WEP_AP_PID"

log_verbose "  Moving $PHY_WPS_AP → WPS AP (PID $WPS_AP_PID)..."
iw phy "$PHY_WPS_AP" set netns "$WPS_AP_PID"

log_verbose "  Moving $PHY_ENTERPRISE_AP → Enterprise AP (PID $ENTERPRISE_AP_PID)..."
iw phy "$PHY_ENTERPRISE_AP" set netns "$ENTERPRISE_AP_PID"

log_verbose "  Moving $PHY_EAPTLS_AP → EAP-TLS AP (PID $EAPTLS_AP_PID)..."
iw phy "$PHY_EAPTLS_AP" set netns "$EAPTLS_AP_PID"

log_verbose "  Moving $PHY_SAE_AP → SAE AP (PID $SAE_AP_PID)..."
iw phy "$PHY_SAE_AP" set netns "$SAE_AP_PID"

log_verbose "  Moving $PHY_OWE_AP → OWE AP (PID $OWE_AP_PID)..."
iw phy "$PHY_OWE_AP" set netns "$OWE_AP_PID"

# Move attacker phys into attacker container
for phy in "${PHYS_ATTACKER[@]}"; do
    log_verbose "  Moving ${phy} → Attacker..."
    iw phy "$phy" set netns "$ATTACKER_PID"
done

log_verbose "${GREEN}  [+] All AP and attacker phys moved.${NC}"

# Verify phys actually appeared in container namespaces
sleep 1
AP_IFACES=$(nsenter -t "$AP_PID" -n iw dev 2>/dev/null | awk '/Interface/{print $2}' || true)
WEP_AP_IFACES=$(nsenter -t "$WEP_AP_PID" -n iw dev 2>/dev/null | awk '/Interface/{print $2}' || true)
if [ -z "$AP_IFACES" ]; then
    echo -e "${RED}[!] WARNING: No wireless interface appeared in AP container after moving $PHY_AP${NC}"
    echo "    Checking rfkill in AP namespace..."
    nsenter -t "$AP_PID" -n rfkill list 2>/dev/null || true
    nsenter -t "$AP_PID" -n rfkill unblock all 2>/dev/null || true
    sleep 1
    AP_IFACES=$(nsenter -t "$AP_PID" -n iw dev 2>/dev/null | awk '/Interface/{print $2}' || true)
    if [ -z "$AP_IFACES" ]; then
        echo -e "${RED}[!] Still no interface. Trying iw phy list inside namespace...${NC}"
        nsenter -t "$AP_PID" -n iw phy 2>/dev/null | head -5 || true
    fi
fi
log_verbose "  AP container interfaces:     ${AP_IFACES:-NONE}"
log_verbose "  WEP AP container interfaces: ${WEP_AP_IFACES:-NONE}"

# Verify (only client phys + real hardware should remain on host)
HOST_WLAN=$(iw dev 2>/dev/null | grep -c "Interface wlan" || true)
log_verbose "${GREEN}  [+] Remaining wlan interfaces on host: ${HOST_WLAN} (client phys pending)${NC}"

# --- Wait for APs to become healthy ---
echo -e "${YELLOW}[3/4] Waiting for APs to start hostapd...${NC}"
TIMEOUT=120
ELAPSED=0
AP_CONTAINERS=("wifi-lab-ap" "wifi-lab-wep-ap" "wifi-lab-wps-ap" "wifi-lab-enterprise-ap" "wifi-lab-eaptls-ap" "wifi-lab-sae-ap" "wifi-lab-owe-ap")
while true; do
    ALL_HEALTHY=true
    for container in "${AP_CONTAINERS[@]}"; do
        if ! docker inspect --format='{{.State.Health.Status}}' "$container" 2>/dev/null | grep -q "healthy"; then
            ALL_HEALTHY=false
            break
        fi
    done
    if $ALL_HEALTHY; then break; fi
    sleep 2
    ELAPSED=$((ELAPSED + 2))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo -e "${RED}[!] APs did not become healthy in ${TIMEOUT}s.${NC}"
        for container in "${AP_CONTAINERS[@]}"; do
            STATUS=$(docker inspect --format='{{.State.Health.Status}}' "$container" 2>/dev/null || echo "unknown")
            echo "    $container: $STATUS"
        done
        echo "    Check logs: docker logs <container-name>"
        exit 1
    fi
    if [ "$VERBOSE" -eq 1 ]; then
        printf "  Waiting... (%ds)\r" "$ELAPSED"
    fi
done
log_verbose ""
echo -e "${GREEN}  [+] All APs are healthy and broadcasting.${NC}"

# Stage 2: Now start clients and router-webs (they depend on APs healthy)
echo -e "${YELLOW}[4/4] Starting clients and router-webs...${NC}"
$COMPOSE up -d client router-web wep-client wep-router-web \
    wps-router-web enterprise-client enterprise-router-web \
    eaptls-client eaptls-router-web \
    sae-client sae-router-web owe-client owe-router-web > /dev/null 2>&1
sleep 3

# Move phy1 → WPA2 Client
CLIENT_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-client)
if [ -z "$CLIENT_PID" ] || [ "$CLIENT_PID" = "0" ]; then
    echo -e "${RED}[!] Client container is not running.${NC}"
    exit 1
fi
log_verbose "  Client PID:       $CLIENT_PID"
log_verbose "  Moving $PHY_CLIENT → Client..."
iw phy "$PHY_CLIENT" set netns "$CLIENT_PID"

# Move phy3 → WEP Client
WEP_CLIENT_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-wep-client)
if [ -z "$WEP_CLIENT_PID" ] || [ "$WEP_CLIENT_PID" = "0" ]; then
    echo -e "${RED}[!] WEP Client container is not running.${NC}"
    exit 1
fi
log_verbose "  WEP Client PID:   $WEP_CLIENT_PID"
log_verbose "  Moving $PHY_WEP_CLIENT → WEP Client..."
iw phy "$PHY_WEP_CLIENT" set netns "$WEP_CLIENT_PID"

# Move phy6 → Enterprise Client
ENTERPRISE_CLIENT_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-enterprise-client)
if [ -z "$ENTERPRISE_CLIENT_PID" ] || [ "$ENTERPRISE_CLIENT_PID" = "0" ]; then
    echo -e "${RED}[!] Enterprise Client container is not running.${NC}"
    exit 1
fi
log_verbose "  Enterprise Client PID: $ENTERPRISE_CLIENT_PID"
log_verbose "  Moving $PHY_ENTERPRISE_CLIENT → Enterprise Client..."
iw phy "$PHY_ENTERPRISE_CLIENT" set netns "$ENTERPRISE_CLIENT_PID"

# Move phy8 → EAP-TLS Client
EAPTLS_CLIENT_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-eaptls-client)
if [ -z "$EAPTLS_CLIENT_PID" ] || [ "$EAPTLS_CLIENT_PID" = "0" ]; then
    echo -e "${RED}[!] EAP-TLS Client container is not running.${NC}"
    exit 1
fi
log_verbose "  EAP-TLS Client PID: $EAPTLS_CLIENT_PID"
log_verbose "  Moving $PHY_EAPTLS_CLIENT → EAP-TLS Client..."
iw phy "$PHY_EAPTLS_CLIENT" set netns "$EAPTLS_CLIENT_PID"

# Move phy10 → SAE Client
SAE_CLIENT_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-sae-client)
if [ -z "$SAE_CLIENT_PID" ] || [ "$SAE_CLIENT_PID" = "0" ]; then
    echo -e "${RED}[!] SAE Client container is not running.${NC}"
    exit 1
fi
log_verbose "  SAE Client PID:    $SAE_CLIENT_PID"
log_verbose "  Moving $PHY_SAE_CLIENT → SAE Client..."
iw phy "$PHY_SAE_CLIENT" set netns "$SAE_CLIENT_PID"

# Move phy12 → OWE Client
OWE_CLIENT_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-owe-client)
if [ -z "$OWE_CLIENT_PID" ] || [ "$OWE_CLIENT_PID" = "0" ]; then
    echo -e "${RED}[!] OWE Client container is not running.${NC}"
    exit 1
fi
log_verbose "  OWE Client PID:    $OWE_CLIENT_PID"
log_verbose "  Moving $PHY_OWE_CLIENT → OWE Client..."
iw phy "$PHY_OWE_CLIENT" set netns "$OWE_CLIENT_PID"

log_verbose "${GREEN}  [+] All phy devices moved. Host network is clean.${NC}"
HOST_WLAN=$(iw dev 2>/dev/null | grep -c "Interface wlan" || true)
log_verbose "${GREEN}  [+] Remaining virtual wlan on host: ${HOST_WLAN} (should be 0)${NC}"

# Wait for clients to connect
sleep 5

# --- Print status ---
echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║              Lab is UP and RUNNING!                  ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  ${CYAN}--- Network 1 (WPA2-PSK) ---${NC}"
echo -e "  ${CYAN}SSID:${NC}            CorpNet"
echo -e "  ${CYAN}Security:${NC}        WPA2-PSK"
echo -e "  ${CYAN}Channel:${NC}         6"
echo -e "  ${CYAN}Router IP:${NC}       10.0.0.1"
echo ""
echo -e "  ${CYAN}--- Network 2 (WEP) ---${NC}"
echo -e "  ${CYAN}SSID:${NC}            CorpNet-Legacy"
echo -e "  ${CYAN}Security:${NC}        WEP (Open Auth)"
echo -e "  ${CYAN}Channel:${NC}         3"
echo -e "  ${CYAN}Router IP:${NC}       10.0.1.1"
echo ""
echo -e "  ${CYAN}--- Network 3 (WPS) ---${NC}"
echo -e "  ${CYAN}SSID:${NC}            CorpNet-IoT"
echo -e "  ${CYAN}Security:${NC}        WPA2-PSK + WPS"
echo -e "  ${CYAN}Channel:${NC}         9"
echo -e "  ${CYAN}Router IP:${NC}       10.0.2.1"
echo ""
echo -e "  ${CYAN}--- Network 4 (WPA-Enterprise) ---${NC}"
echo -e "  ${CYAN}SSID:${NC}            CorpNet-Secure"
echo -e "  ${CYAN}Security:${NC}        WPA-EAP (PEAP/MSCHAPv2)"
echo -e "  ${CYAN}Channel:${NC}         11"
echo -e "  ${CYAN}Router IP:${NC}       10.0.3.1"
echo ""
echo -e "  ${CYAN}--- Network 5 (EAP-TLS) ---${NC}"
echo -e "  ${CYAN}SSID:${NC}            CorpNet-CertAuth"
echo -e "  ${CYAN}Security:${NC}        WPA-EAP (TLS)"
echo -e "  ${CYAN}Channel:${NC}         1"
echo -e "  ${CYAN}Router IP:${NC}       10.0.4.1"
echo ""
echo -e "  ${CYAN}--- Network 6 (WPA3-SAE) ---${NC}"
echo -e "  ${CYAN}SSID:${NC}            CorpNet-WPA3"
echo -e "  ${CYAN}Security:${NC}        WPA3-SAE Transition Mode"
echo -e "  ${CYAN}Channel:${NC}         2"
echo -e "  ${CYAN}Router IP:${NC}       10.0.5.1"
echo ""
echo -e "  ${CYAN}--- Network 7 (OWE) ---${NC}"
echo -e "  ${CYAN}SSID:${NC}            CorpNet-Guest"
echo -e "  ${CYAN}Security:${NC}        OWE Transition Mode (Dual-BSS)"
echo -e "  ${CYAN}Channel:${NC}         7"
echo -e "  ${CYAN}Router IP:${NC}       10.0.6.1"
echo ""
echo -e "  ${CYAN}Your interfaces:${NC} wlan1 — wlan10  (10 interfaces)"
echo ""
echo -e "  ${YELLOW}Objective:${NC} Crack all WiFi networks, connect, access the routers,"
echo -e "             and find the flags on each admin dashboard."
echo ""
echo -e "  ${CYAN}Cheatsheet:${NC}      /opt/cheatsheet.txt (inside attacker)"
echo ""
echo -e "  ${CYAN}Attacker IP:${NC}     172.30.0.100"
echo -e "  ${CYAN}SSH:${NC}             ssh root@172.30.0.100       (password: toor)"
echo -e "  ${CYAN}RDP:${NC}             172.30.0.100:3389           (root / toor)"
echo -e "  ${CYAN}Browser:${NC}         Chromium (default, via RDP)"
echo -e "  ${CYAN}WiFi GUI:${NC}        NetworkManager (system tray, via RDP)"
echo ""
echo -e "  ${GREEN}Host network:${NC}    UNTOUCHED (all interfaces isolated in containers)"
echo ""
echo -e "${YELLOW}Dropping you into the attacker shell...${NC}"
echo ""

docker exec -it wifi-lab-attacker /bin/bash
