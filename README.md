# WiFi Hacking Home Lab

A self-contained WiFi penetration testing lab using Docker and `mac80211_hwsim`.

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Linux Host Kernel                     │
│              mac80211_hwsim (12 radios)                  │
│                                                         │
│  wlan0 ──► AP Container (hostapd + dnsmasq)             │
│  wlan1 ──► Client Container (auto-connects, generates   │
│            handshakes every ~30s)                        │
│  wlan2-10 ► Attacker Container (Kali + full toolkit)    │
│                                                         │
│  10.0.0.1 ► Router Web Panel (Flask app with FLAG)      │
└─────────────────────────────────────────────────────────┘
```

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
sudo bash setup.sh
```

This will:
1. Load `mac80211_hwsim` with 12 virtual radios
2. Build all Docker containers
3. Start the AP, client, router web panel
4. Drop you into the attacker shell with 9 WiFi interfaces

## Objective

1. Use your 9 interfaces (wlan2-wlan10) to discover and attack the WiFi network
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
sudo bash teardown.sh
```

## Files

| File | Purpose |
|------|---------|
| `setup.sh` | One-click lab setup |
| `teardown.sh` | Stop and clean up |
| `docker-compose.yml` | Service definitions |
| `ap/` | Access point config (hostapd, dnsmasq) |
| `client/` | Auto-connecting WiFi client |
| `router-web/` | Flask app serving the flag |
| `attacker/` | Kali-based attack box |
| `scripts/solve.sh` | Reference solution (spoiler!) |
| `loot/` | Shared volume for captures |
