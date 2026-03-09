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
log_verbose "${YELLOW}[2/5] Loading mac80211_hwsim with 11 virtual radios...${NC}"
rmmod mac80211_hwsim 2>/dev/null || true
sleep 1

# Record which phys exist BEFORE loading hwsim (these are real hardware)
EXISTING_PHYS=$(ls /sys/class/ieee80211/ 2>/dev/null | sort)
log_verbose "  Existing hardware phys: ${EXISTING_PHYS:-none}"

modprobe mac80211_hwsim radios=11
sleep 2

# Discover which phys are NEW (hwsim-created)
ALL_PHYS=$(ls /sys/class/ieee80211/ 2>/dev/null | sort)
HWSIM_PHYS=()
for phy in $ALL_PHYS; do
    if ! echo "$EXISTING_PHYS" | grep -qw "$phy"; then
        HWSIM_PHYS+=("$phy")
    fi
done

log_verbose "${GREEN}  [+] Created ${#HWSIM_PHYS[@]} virtual radios: ${HWSIM_PHYS[*]}${NC}"
if [ "${#HWSIM_PHYS[@]}" -lt 11 ]; then
    echo -e "${RED}[!] Expected 11 hwsim phys, got ${#HWSIM_PHYS[@]}.${NC}"
    exit 1
fi

rfkill unblock all 2>/dev/null || true

# Assign roles: first hwsim phy → AP, second → client, rest → attacker
PHY_AP="${HWSIM_PHYS[0]}"
PHY_CLIENT="${HWSIM_PHYS[1]}"
PHYS_ATTACKER=("${HWSIM_PHYS[@]:2}")
log_verbose "  AP phy:       $PHY_AP"
log_verbose "  Client phy:   $PHY_CLIENT"
log_verbose "  Attacker phys: ${PHYS_ATTACKER[*]}"

# --- Create loot directory ---
mkdir -p "$(dirname "$0")/loot"

# --- Build and start containers in stages ---
# We must start AP and attacker FIRST (no dependencies), move phys in,
# THEN start client and router-web (which depend on AP being healthy).
echo -e "${YELLOW}[1/4] Building containers...${NC}"
cd "$(dirname "$0")"
$COMPOSE build > /dev/null 2>&1
echo -e "${GREEN}  [+] Build complete.${NC}"

echo -e "${YELLOW}[2/4] Starting containers and moving phy devices...${NC}"

# Stage 1: Start AP and attacker (no deps, no healthcheck blocking)
$COMPOSE up -d --no-deps ap attacker > /dev/null 2>&1
sleep 3

# Get container PIDs
AP_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-ap)
ATTACKER_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-attacker)

if [ -z "$AP_PID" ] || [ "$AP_PID" = "0" ]; then
    echo -e "${RED}[!] AP container is not running.${NC}"
    exit 1
fi
if [ -z "$ATTACKER_PID" ] || [ "$ATTACKER_PID" = "0" ]; then
    echo -e "${RED}[!] Attacker container is not running.${NC}"
    exit 1
fi

log_verbose "  AP PID:       $AP_PID"
log_verbose "  Attacker PID: $ATTACKER_PID"

# Move AP phy into AP container
log_verbose "  Moving $PHY_AP → AP..."
iw phy "$PHY_AP" set netns "$AP_PID"

# Move attacker phys into attacker container
for phy in "${PHYS_ATTACKER[@]}"; do
    log_verbose "  Moving ${phy} → Attacker..."
    iw phy "$phy" set netns "$ATTACKER_PID"
done

log_verbose "${GREEN}  [+] AP and attacker phys moved.${NC}"

# Verify (only client phy + real hardware should remain on host)
HOST_WLAN=$(iw dev 2>/dev/null | grep -c "Interface wlan" || true)
log_verbose "${GREEN}  [+] Remaining wlan interfaces on host: ${HOST_WLAN} (client phy pending)${NC}"

# --- Wait for AP to become healthy ---
echo -e "${YELLOW}[3/4] Waiting for AP to start hostapd...${NC}"
TIMEOUT=60
ELAPSED=0
while ! docker inspect --format='{{.State.Health.Status}}' wifi-lab-ap 2>/dev/null | grep -q "healthy"; do
    sleep 2
    ELAPSED=$((ELAPSED + 2))
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo -e "${RED}[!] AP did not become healthy in ${TIMEOUT}s.${NC}"
        echo "    Check logs: docker logs wifi-lab-ap"
        exit 1
    fi
    if [ "$VERBOSE" -eq 1 ]; then
        printf "  Waiting... (%ds)\r" "$ELAPSED"
    fi
done
log_verbose ""
echo -e "${GREEN}  [+] AP is healthy and broadcasting.${NC}"

# Stage 2: Now start client and router-web (they depend on AP healthy)
echo -e "${YELLOW}[4/4] Starting client and router-web...${NC}"
$COMPOSE up -d client router-web > /dev/null 2>&1
sleep 3

# Move phy1 → Client
CLIENT_PID=$(docker inspect -f '{{.State.Pid}}' wifi-lab-client)
if [ -z "$CLIENT_PID" ] || [ "$CLIENT_PID" = "0" ]; then
    echo -e "${RED}[!] Client container is not running.${NC}"
    exit 1
fi
log_verbose "  Client PID:   $CLIENT_PID"
log_verbose "  Moving $PHY_CLIENT → Client..."
iw phy "$PHY_CLIENT" set netns "$CLIENT_PID"

log_verbose "${GREEN}  [+] All phy devices moved. Host network is clean.${NC}"
HOST_WLAN=$(iw dev 2>/dev/null | grep -c "Interface wlan" || true)
log_verbose "${GREEN}  [+] Remaining virtual wlan on host: ${HOST_WLAN} (should be 0)${NC}"

# Wait for client to connect
sleep 5

# --- Print status ---
echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║              Lab is UP and RUNNING!                  ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  ${CYAN}Target SSID:${NC}     CorpNet"
echo -e "  ${CYAN}Security:${NC}        WPA2-PSK"
echo -e "  ${CYAN}Channel:${NC}         6"
echo -e "  ${CYAN}Your interfaces:${NC} wlan1 — wlan9  (9 interfaces)"
echo -e "  ${CYAN}Router IP:${NC}       10.0.0.1 (after connecting)"
echo ""
echo -e "  ${YELLOW}Objective:${NC} Crack the WiFi, connect, access the router,"
echo -e "             and find the flag on the admin dashboard."
echo ""
echo -e "  ${CYAN}Cheatsheet:${NC}      /opt/cheatsheet.txt (inside attacker)"
echo -e "  ${CYAN}Solve script:${NC}    /opt/scripts/solve.sh (spoiler!)"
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
