# WiFi Hacking Home Lab

A self-contained WiFi penetration testing lab using Docker and `mac80211_hwsim`.
Your host network stays **completely untouched** — all wireless interfaces are isolated inside container namespaces.

## Architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│                        Linux Host Kernel                              │
│                  mac80211_hwsim (23 radios)                            │
│                                                                       │
│  setup.sh moves phy devices into container namespaces:                │
│                                                                       │
│  phy(N)          → WPA2 AP            (wlan0, CorpNet, CH 6)          │
│  phy(N+1)        → WPA2 Client        (wlan1, auto-connects)          │
│  phy(N+2)        → WEP AP             (wlan0, CorpNet-Legacy, CH 3)   │
│  phy(N+3)        → WEP Client         (wlan1, auto-connects)          │
│  phy(N+4)        → WPS AP             (wlan0, CorpNet-IoT, CH 9)      │
│  phy(N+5)        → Enterprise AP      (wlan0, CorpNet-Secure, CH 11)  │
│  phy(N+6)        → Enterprise Client  (wlan1, PEAP/MSCHAPv2)          │
│  phy(N+7)        → EAP-TLS AP         (wlan0, CorpNet-CertAuth, CH 1) │
│  phy(N+8)        → EAP-TLS Client     (wlan1, cert-based auth)        │
│  phy(N+9)        → SAE AP             (wlan0, CorpNet-WPA3, CH 2)     │
│  phy(N+10)       → SAE Client         (wlan1, SAE+WPA-PSK transition) │
│  phy(N+11)       → OWE AP             (wlan0, CorpNet-Guest, CH 7)    │
│  phy(N+12)       → OWE Client         (wlan1, OWE transition mode)    │
│  phy(N+13…N+22)  → Attacker Container (wlan1–wlan10)                  │
│                                                                       │
│  After setup: 0 virtual interfaces remain on the host.                │
│                                                                       │
│  Docker Bridge Network: 172.30.0.0/24                                 │
│    WPA2 AP:          172.30.0.10  (WiFi: 10.0.0.1/24)                │
│    WPA2 Client:      172.30.0.20                                      │
│    WEP AP:           172.30.0.11  (WiFi: 10.0.1.1/24)                │
│    WEP Client:       172.30.0.21                                      │
│    WPS AP:           172.30.0.12  (WiFi: 10.0.2.1/24)                │
│    Enterprise AP:    172.30.0.13  (WiFi: 10.0.3.1/24)                │
│    Enterprise Client:172.30.0.22                                      │
│    EAP-TLS AP:       172.30.0.14  (WiFi: 10.0.4.1/24)                │
│    EAP-TLS Client:   172.30.0.23                                      │
│    SAE AP:           172.30.0.15  (WiFi: 10.0.5.1/24)                │
│    SAE Client:       172.30.0.24                                      │
│    OWE AP:           172.30.0.16  (WiFi: 10.0.6.1/24)                │
│    OWE Client:       172.30.0.25                                      │
│    Attacker:         172.30.0.100 (SSH + RDP + xfce4)                 │
└──────────────────────────────────────────────────────────────────────┘
```

**How it works:** `mac80211_hwsim` creates virtual radios on the host (unavoidable — kernel module). `setup.sh` then moves each phy device into the correct container's network namespace using `iw phy set netns`. The wireless simulation still works across namespaces because it operates at the kernel level. The host's real WiFi and network are never touched.

## Requirements

### Hardware
- **RAM:** 8 GB recommended (6 GB for containers + headroom)
- **Disk:** ~8 GB free (Kali image ~2.5 GB, tools ~4 GB, other images ~1.5 GB)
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
1. Load `mac80211_hwsim` with 23 virtual radios
2. Build all Docker containers
3. Move phy devices into container namespaces (host network untouched)
4. Start all APs, clients, router web panels, and attacker
5. Drop you into the attacker shell with 10 WiFi interfaces (wlan1–wlan10)

## Remote Access (Attacker Box)

| Service | Address                | Credentials  |
|---------|------------------------|--------------|
| SSH     | `ssh root@172.30.0.100`| root / toor  |
| RDP     | `172.30.0.100:3389`    | root / toor  |
| Shell   | `docker exec -it wifi-lab-attacker /bin/bash` | — |

Connect via RDP:
```bash
xfreerdp3 /v:172.30.0.100 /u:root /p:toor /cert:ignore
```

## Attack Scenarios

### Network 1: CorpNet (WPA2-PSK) — Beginner
| Attack | Description |
|--------|-------------|
| **Handshake Capture** | Deauth client → capture 4-way handshake → dictionary crack |
| **PMKID** | Client-less attack — capture PMKID from AP's first EAPOL message |

### Network 2: CorpNet-Legacy (WEP) — Intermediate
| Attack | Description |
|--------|-------------|
| **IV Collection** | ARP replay → collect IVs → PTW/Korek crack |
| **Fragmentation** | Obtain PRGA keystream → forge packets → crack |

### Network 3: CorpNet-IoT (WPS) — Intermediate
| Attack | Description |
|--------|-------------|
| **WPS PIN Brute-force** | Reaver/Bully brute-force the 8-digit WPS PIN |

### Network 4: CorpNet-Secure (WPA-Enterprise) — Advanced
| Attack | Description |
|--------|-------------|
| **Evil-Twin** | Rogue AP with hostapd-mana → capture MSCHAPv2 → crack |
| **Brute-force** | Direct credential brute-force via EAP |
| **EAP Downgrade** | Force GTC instead of MSCHAPv2 → capture plaintext password |
| **PEAP Relay** | Relay authentication via wpa_sycophant |

### Network 6: CorpNet-WPA3 (WPA3-SAE Transition) — Advanced
| Attack | Description |
|--------|-------------|
| **SAE Downgrade** | Force client from SAE to WPA2-PSK via rogue AP → crack offline |
| **SAE Online Brute-force** | wacker tool does live SAE auth attempts with wordlist |
| **SAE Collider Evil Twin** | BSSID collision + open rogue AP → captive portal |

### Network 7: CorpNet-Guest (OWE Transition) — Advanced
| Attack | Description |
|--------|-------------|
| **OWE Evil Twin** | Clone open transition BSS → serve captive portal |
| **OWE Transition Mode** | Clone both OWE + Open BSSIDs → intercept clients |

## Interface Modes Available

All 10 attacker interfaces support:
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
| `ap/` | WPA2 access point (hostapd + dnsmasq, SSID: CorpNet, WPA2-PSK) |
| `client/` | WPA2 auto-connecting client (generates handshakes + cleartext HTTP traffic) |
| `wep-ap/` | WEP access point (hostapd + dnsmasq, SSID: CorpNet-Legacy, WEP) |
| `wep-client/` | WEP auto-connecting client (generates IVs + cleartext HTTP traffic) |
| `wps-ap/` | WPS access point (hostapd + dnsmasq, SSID: CorpNet-IoT, WPA2+WPS) |
| `enterprise-ap/` | Enterprise AP (hostapd + FreeRADIUS, SSID: CorpNet-Secure, WPA-EAP) |
| `enterprise-client/` | Enterprise client (PEAP/MSCHAPv2, no CA validation) |
| `eaptls-ap/` | EAP-TLS AP (hostapd + FreeRADIUS, SSID: CorpNet-CertAuth) |
| `eaptls-client/` | EAP-TLS client (cert auth, no CA validation) |
| `sae-ap/` | WPA3-SAE AP (hostapd + dnsmasq, SSID: CorpNet-WPA3, SAE transition mode) |
| `sae-client/` | SAE client (SAE + WPA-PSK, MFP optional — downgrade vulnerable) |
| `owe-ap/` | OWE AP (hostapd + dnsmasq, SSID: CorpNet-Guest, OWE transition dual-BSS) |
| `owe-client/` | OWE client (OWE transition mode) |
| `router-web/` | Flask admin panel serving flags (shared by all networks) |
| `attacker/` | Kali attack box (aircrack-ng, hashcat, hostapd-mana, wacker, eaphammer, etc.) |
| `scripts/` | Automated reference solutions for each attack (spoilers!) |
| `loot/` | Shared volume for captures and cracked data |
