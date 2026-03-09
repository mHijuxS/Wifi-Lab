# WiFi Hacking Home Lab

A self-contained WiFi penetration testing lab using Docker and `mac80211_hwsim`.
Your host network stays **completely untouched** — all wireless interfaces are isolated inside container namespaces.

## Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                      Linux Host Kernel                        │
│                mac80211_hwsim (11 radios)                      │
│                                                               │
│  setup.sh moves phy devices into container namespaces:        │
│                                                               │
│  phy(N)       → AP Container    (wlan0, hostapd + dnsmasq)    │
│  phy(N+1)     → Client Container (wlan1, auto-connects)       │
│  phy(N+2…N+10)→ Attacker Container (wlan1–wlan9)              │
│                                                               │
│  After setup: 0 virtual interfaces remain on the host.        │
│                                                               │
│  Docker Bridge Network: 172.30.0.0/24                         │
│    AP:       172.30.0.10  (WiFi: 10.0.0.1/24)                │
│    Client:   172.30.0.20                                      │
│    Attacker: 172.30.0.100 (SSH + RDP + Chromium + xfce4)      │
│    Router:   shares AP namespace, binds 10.0.0.1:80           │
└──────────────────────────────────────────────────────────────┘
```

**How it works:** `mac80211_hwsim` creates virtual radios on the host (unavoidable — kernel module). `setup.sh` then moves each phy device into the correct container's network namespace using `iw phy set netns`. The wireless simulation still works across namespaces because it operates at the kernel level. The host's real WiFi and network are never touched.

## Requirements

### Hardware
- **RAM:** 4 GB minimum (2 GB for containers + headroom)
- **Disk:** ~5 GB free (Kali image ~2.5 GB, tools + desktop ~2 GB, other images ~500 MB)
- **CPU:** Any x86_64 processor

### Software
- **OS:** Linux (bare metal or VM with nested virtualization). WSL and macOS are **not supported** — `mac80211_hwsim` is a Linux kernel module
- **Kernel module:** `mac80211_hwsim` — check with `modinfo mac80211_hwsim`
  - Debian/Ubuntu: `sudo apt install linux-modules-extra-$(uname -r)`
  - Arch: included in the default kernel
  - Fedora: included in the default kernel
- **Docker:** Docker Engine 20.10+ with Compose v2 (`docker compose`) or v1 (`docker-compose`)
- **Root access:** required for loading kernel modules and privileged containers

## Quick Start

```bash
sudo ./setup.sh        # quiet output (errors + progress steps only)
sudo ./setup.sh -v     # verbose output (phy assignments, PIDs, interface moves, etc.)
```

This will:
1. Load `mac80211_hwsim` with 11 virtual radios
2. Build all Docker containers
3. Move phy devices into container namespaces (host network untouched)
4. Start the AP, client, router web panel, and attacker
5. Drop you into the attacker shell with 9 WiFi interfaces (wlan1–wlan9)

## Remote Access (Attacker Box)

The attacker container runs SSH, xRDP, and a full xfce4 desktop with Chromium and NetworkManager.

| Service | Address                | Credentials  |
|---------|------------------------|--------------|
| SSH     | `ssh root@172.30.0.100`| root / toor  |
| RDP     | `172.30.0.100:3389`    | root / toor  |
| Shell   | `docker exec -it wifi-lab-attacker /bin/bash` | — |

Connect via RDP:
```bash
xfreerdp3 /v:172.30.0.100 /u:root /p:toor /cert:ignore
```

The desktop includes:
- **Chromium** (default browser, for accessing the router panel after cracking)
- **NetworkManager** (WiFi icon in system tray for GUI wireless management)
- **xfce4-terminal** (for running attack tools)

## Objective

1. Use your 9 interfaces (wlan1–wlan9) to discover and attack the WiFi network
2. Capture a WPA2 handshake (deauth the client to force a reconnect)
3. Crack the password (it's weak — in rockyou top 10k)
4. Connect to the network
5. Sniff HTTP traffic (the client POSTs credentials in cleartext every 30s)
6. Access the router admin panel at `http://10.0.0.1`
7. Find the flag on the dashboard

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
| `setup.sh` | Loads kernel module, starts containers, moves phys into namespaces (`-v` for verbose) |
| `teardown.sh` | Stops containers and unloads kernel module |
| `docker-compose.yml` | Service definitions with custom bridge network (172.30.0.0/24) |
| `ap/` | Access point (hostapd + dnsmasq, SSID: CorpNet, WPA2-PSK) |
| `client/` | Auto-connecting client (generates handshakes + cleartext HTTP traffic) |
| `router-web/` | Flask admin panel serving the flag at 10.0.0.1 |
| `attacker/` | Kali attack box (aircrack-ng, hashcat, nmap, Wireshark, Chromium, xfce4) |
| `scripts/solve.sh` | Automated reference solution (spoiler!) |
| `loot/` | Shared volume for captures and cracked data |
