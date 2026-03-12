FROM kalilinux/kali-rolling

ENV DEBIAN_FRONTEND=noninteractive

# Install WiFi hacking toolkit + SSH + RDP (xfce4 desktop)
RUN apt-get update && apt-get install -y --no-install-recommends \
    aircrack-ng \
    wpasupplicant \
    hostapd \
    iw \
    iproute2 \
    wireless-tools \
    net-tools \
    tcpdump \
    wireshark-common \
    tshark \
    hashcat \
    john \
    reaver \
    mdk4 \
    hcxdumptool \
    hcxtools \
    macchanger \
    nmap \
    curl \
    wget \
    iputils-ping \
    dnsutils \
    procps \
    rfkill \
    pciutils \
    nano \
    vim \
    less \
    bash-completion \
    isc-dhcp-client \
    kmod \
    openssh-server \
    xrdp \
    xorgxrdp \
    xfce4 \
    xfce4-terminal \
    dbus-x11 \
    chromium \
    network-manager \
    network-manager-gnome \
    udev \
    tmux \
    && rm -rf /var/lib/apt/lists/*

# Configure SSH
RUN mkdir -p /var/run/sshd && \
    echo 'root:toor' | chpasswd && \
    sed -i 's/#PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config && \
    sed -i 's/#PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config

# Configure xrdp to use xfce4 via Xorg
RUN echo "xfce4-session" > /root/.xsession && \
    sed -i '/^\[Xorg\]/,/^\[/{s/^port=.*/port=-1/}' /etc/xrdp/xrdp.ini && \
    sed -i 's/^autorun=.*/autorun=Xorg/' /etc/xrdp/xrdp.ini && \
    printf '#!/bin/sh\nunset DBUS_SESSION_BUS_ADDRESS\nexport XDG_SESSION_TYPE=x11\nexec xfce4-session\n' > /etc/xrdp/startwm.sh && \
    chmod +x /etc/xrdp/startwm.sh

# Configure NetworkManager to manage only wlan9 (leave wlan1-8 for aircrack)
RUN mkdir -p /etc/NetworkManager/conf.d && \
    printf '[main]\nplugins=keyfile\n\n[keyfile]\nunmanaged-devices=interface-name:wlan1;interface-name:wlan2;interface-name:wlan3;interface-name:wlan4;interface-name:wlan5;interface-name:wlan6;interface-name:wlan7;interface-name:wlan8\n\n[device]\nwifi.scan-rand-mac-address=no\n' \
    > /etc/NetworkManager/conf.d/10-wifi-lab.conf

# Set Chromium as default browser (with --no-sandbox for root in container)
RUN update-alternatives --set x-www-browser /usr/bin/chromium 2>/dev/null || true && \
    update-alternatives --set gnome-www-browser /usr/bin/chromium 2>/dev/null || true && \
    mkdir -p /etc/chromium.d && \
    echo 'CHROMIUM_FLAGS="--no-sandbox"' > /etc/chromium.d/no-sandbox

# Download a small wordlist (top 10k from rockyou)
RUN mkdir -p /opt/wordlists && \
    if [ -f /usr/share/wordlists/rockyou.txt.gz ]; then \
        zcat /usr/share/wordlists/rockyou.txt.gz | head -10000 > /opt/wordlists/rockyou-top10k.txt; \
    elif [ -f /usr/share/wordlists/rockyou.txt ]; then \
        head -10000 /usr/share/wordlists/rockyou.txt > /opt/wordlists/rockyou-top10k.txt; \
    fi; \
    if [ ! -s /opt/wordlists/rockyou-top10k.txt ]; then \
        echo -e "password\n123456\n12345678\nqwerty\nabc123\nmonkey\n1234567\nletmein\ntrustno1\ndragon\nbaseball\niloveyou\nmaster\nsunshine\nsunshine1\nashley\nmichael\nshadow\n123123\n654321" \
        > /opt/wordlists/rockyou-top10k.txt; \
    fi

# Wrap airmon-ng to show correct driver for hwsim interfaces
RUN REAL=$(which airmon-ng) && \
    mv "$REAL" "${REAL}.real" && \
    printf '#!/bin/bash\n"%s.real" "$@" 2>&1 | sed "s/??????/mac80211_hwsim/g; s/non-mac80211 device? (report this!)/virtual hwsim radio/g"\n' "$REAL" > "$REAL" && \
    chmod +x "$REAL"

# Generate WEP key wordlist (1000 random hex keys including the target)
RUN mkdir -p /opt/wordlists && \
    python3 -c "import random; keys = set(['3344552211']); [keys.add(''.join(random.choices('0123456789abcdef', k=10))) for _ in range(1500) if len(keys) < 1000]; keys = list(keys); random.shuffle(keys); open('/opt/wordlists/wep-keys.txt', 'w').write('\n'.join(keys) + '\n')"

# Copy cheatsheet, WEP bruteforce script, and entrypoint
COPY cheatsheet.txt /opt/cheatsheet.txt
COPY wep-bruteforce.py /opt/wep-bruteforce.py
RUN chmod +x /opt/wep-bruteforce.py
COPY entrypoint.sh /opt/entrypoint.sh
RUN chmod +x /opt/entrypoint.sh

WORKDIR /opt
CMD ["/opt/entrypoint.sh"]
