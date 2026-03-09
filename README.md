# WiFi Hacking Home Lab

A self-contained WiFi penetration testing lab using Docker and `mac80211_hwsim`.

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Linux Host Kernel                     │
│              mac80211_hwsim (11 radios)                  │
│                                                         │
│  setup.sh moves phy devices into container namespaces:  │
│                                                         │
│  phy(N)   ──► AP Container (hostapd + dnsmasq)          │
│  phy(N+1) ──► Client Container (auto-connects)          │
│  phy(N+2…N+10) ──► Attacker Container (Kali toolkit)    │
│                                                         │
│  Host network stays UNTOUCHED — no wlan interfaces      │
│  remain on the host after setup.                        │
│                                                         │
│  10.0.0.1 ──► Router Web Panel (Flask app with FLAG)    │
│               (shares AP container's network namespace) │
└─────────────────────────────────────────────────────────┘
```

**How it works:** `mac80211_hwsim` creates virtual radios on the host (unavoidable — kernel module). `setup.sh` then moves each phy device into the correct container's network namespace using `iw phy set netns`. The wireless simulation still works across namespaces because it operates at the kernel level.

## Requirements

### Hardware
- **RAM:** 4 GB minimum (2 GB for containers + headroom)
- **Disk:** ~5 GB free (Kali base image ~2.5 GB, tools ~1.5 GB, other images ~500 MB, captures/wordlists ~500 MB)
- **CPU:** Any x86_64 processor (no special features needed)

### Software
- **OS:** Linux (bare metal or VM with nested virtualization). WSL and macOS are **not supported** — `mac80211_hwsim` is a Linux kernel module
- **Kernel module:** `mac80211_hwsim` — check with `modinfo mac80211_hwsim`
  - Debian/Ubuntu: `sudo apt install linux-modules-extra-$(uname -r)`
  - Arch: included in the default kernel
  - Fedora: included in the default kernel
- **Docker:** Docker Engine 20.10+ with Compose v2 (`docker compose`)
- **Root access:** required for loading kernel modules and privileged containers

## Quick Start

```bash
sudo ./setup.sh
```

This will:
1. Load `mac80211_hwsim` with 11 virtual radios
2. Build all Docker containers
3. Move phy devices into container namespaces (host network untouched)
4. Start the AP, client, router web panel
5. Drop you into the attacker shell with 9 WiFi interfaces (wlan1–wlan9)

## Objective

1. Use your 9 interfaces (wlan1–wlan9) to discover and attack the WiFi network
2. Capture a WPA2 handshake
3. Crack the password (it's weak — in rockyou top 10k)
4. Connect to the network
5. Access the router admin panel at `http://10.0.0.1`
6. Find the flag on the dashboard

## Interface Modes Available

All 9 attacker interfaces support:
- **Managed** — connect to APs
- **Monitor** — passive sniffing + packet injection
- **Ad-Hoc (IBSS)** — peer-to-peer
- **Mesh** — mesh networking

## Teardown

```bash
sudo ./teardown.sh
```

## Files

| File | Purpose |
|------|---------|
| `setup.sh` | One-click lab setup (loads module, starts containers, moves phys) |
| `teardown.sh` | Stop containers and unload kernel module |
| `docker-compose.yml` | Service definitions (namespace-isolated) |
| `ap/` | Access point config (hostapd, dnsmasq) |
| `client/` | Auto-connecting WiFi client |
| `router-web/` | Flask app serving the flag |
| `attacker/` | Kali-based attack box with interface renaming entrypoint |
| `scripts/solve.sh` | Reference solution (spoiler!) |
| `loot/` | Shared volume for captures |
