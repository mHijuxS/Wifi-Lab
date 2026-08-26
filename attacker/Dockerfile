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
    libcurl4-openssl-dev \
    libpcap-dev \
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
    asleap \
    hostapd-mana \
    hostapd-wpe \
    wpa-sycophant \
    python3-flask \
    dnsmasq \
    iptables \
    openssl \
    pyenv \
    build-essential \
    zlib1g-dev \
    libffi-dev \
    libssl-dev \
    libreadline-dev \
    libbz2-dev \
    libsqlite3-dev \
    git \
    && rm -rf /var/lib/apt/lists/*

# Build hcxdumptool 6.2.5 + hcxtools 6.2.5 from source (v6 CLI) — before OpenSSL 1.0 swap
RUN git clone --depth 1 --branch 6.2.5 https://github.com/ZerBea/hcxdumptool.git /tmp/hcxdumptool && \
    cd /tmp/hcxdumptool && make && make install && rm -rf /tmp/hcxdumptool
RUN git clone --depth 1 --branch 6.2.5 https://github.com/ZerBea/hcxtools.git /tmp/hcxtools && \
    cd /tmp/hcxtools && make && make install && rm -rf /tmp/hcxtools

# hostapd-wpe: swap to OpenSSL 1.0, build from source, then restore modern OpenSSL
# Step 1: Download and swap to OpenSSL 1.0
RUN mkdir -p /opt/hostapd-wpe-deps && \
    wget -q http://security.ubuntu.com/ubuntu/pool/main/o/openssl1.0/libssl1.0.0_1.0.2n-1ubuntu5.13_amd64.deb \
        -O /opt/hostapd-wpe-deps/libssl1.0.0.deb && \
    wget -q https://security.ubuntu.com/ubuntu/pool/main/o/openssl1.0/libssl1.0-dev_1.0.2n-1ubuntu5.13_amd64.deb \
        -O /opt/hostapd-wpe-deps/libssl1.0-dev.deb && \
    dpkg -i /opt/hostapd-wpe-deps/libssl1.0.0.deb && \
    apt-get purge -y libssl-dev && \
    dpkg -i /opt/hostapd-wpe-deps/libssl1.0-dev.deb
# Step 2: Download source, patch, and build
RUN wget -q https://w1.fi/releases/hostapd-2.6.tar.gz -O /tmp/hostapd-2.6.tar.gz && \
    tar xzf /tmp/hostapd-2.6.tar.gz -C /opt && \
    rm /tmp/hostapd-2.6.tar.gz && \
    git clone --depth 1 https://github.com/OpenSecurityResearch/hostapd-wpe.git /opt/hostapd-wpe && \
    cp /opt/hostapd-wpe/hostapd-wpe.patch /opt/ && \
    cd /opt/hostapd-2.6 && \
    patch -p1 < /opt/hostapd-wpe.patch && \
    cd hostapd && \
    make -j$(nproc) && \
    cp hostapd-wpe /usr/local/bin/ && \
    mkdir -p /etc/hostapd-wpe && \
    cp -r /opt/hostapd-wpe/etc/hostapd-wpe/* /etc/hostapd-wpe/ 2>/dev/null || true
# Step 3: Restore modern libssl-dev + deps removed by purge
RUN apt-get update && apt-get install -y --no-install-recommends \
    libssl-dev libnl-3-dev libnl-genl-3-dev pyenv \
    && rm -rf /var/lib/apt/lists/*

# Install Python 2 via pyenv for air-hammer (after OpenSSL restore)
ENV PYENV_ROOT="/root/.pyenv"
ENV PATH="$PYENV_ROOT/bin:$PYENV_ROOT/shims:$PATH"
RUN CFLAGS="-std=c11" pyenv install 2.7.18 && \
    PYENV_VERSION=2.7.18 pip install --no-cache-dir pexpect wpa_supplicant

# Install air-hammer (requires Python 2)
RUN git clone --depth 1 https://github.com/Wh1t3Rh1n0/air-hammer.git /opt/air-hammer && \
    chmod +x /opt/air-hammer/air-hammer.py && \
    printf '#!/bin/bash\nexec /root/.pyenv/versions/2.7.18/bin/python /opt/air-hammer/air-hammer.py "$@"\n' > /usr/local/bin/air-hammer && \
    chmod +x /usr/local/bin/air-hammer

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

# Configure NetworkManager to manage only wlan10 (leave wlan1-9 for aircrack)
RUN mkdir -p /etc/NetworkManager/conf.d && \
    printf '[main]\nplugins=keyfile\n\n[keyfile]\nunmanaged-devices=interface-name:wlan1;interface-name:wlan2;interface-name:wlan3;interface-name:wlan4;interface-name:wlan5;interface-name:wlan6;interface-name:wlan7;interface-name:wlan8;interface-name:wlan9\n\n[device]\nwifi.scan-rand-mac-address=no\n' \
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

# Generate enterprise password wordlist (includes target passwords)
RUN python3 -c "\
import random; \
base = ['password','123456','Welcome1','Summer2025!','letmein','admin','corporate','P@ssw0rd', \
'Company1','Secure123','Winter2024','Spring2025','Password1','qwerty123','iloveyou', \
'trustno1','dragon','master','monkey','abc123','football','shadow','sunshine', \
'princess','michael','superman','batman','access','hello','charlie']; \
extras = [f'Pass{i:04d}' for i in range(200)]; \
words = list(set(base + extras)); random.shuffle(words); \
open('/opt/wordlists/enterprise-wordlist.txt', 'w').write('\n'.join(words) + '\n')"

# Install wacker (SAE online brute-force tool)
# Wacker ships its own patched wpa_supplicant for SAE auth attempts
RUN git clone --depth 1 https://github.com/blunderbuss-wctf/wacker.git /opt/wacker && \
    cd /opt/wacker && \
    chmod +x wacker.py && \
    printf '#!/bin/bash\nexec python3 /opt/wacker/wacker.py "$@"\n' > /usr/local/bin/wacker && \
    chmod +x /usr/local/bin/wacker

# Install wifi-framework (SAE DoS / testing framework)
RUN git clone --depth 1 https://github.com/niccokunzmann/wifi-framework.git /opt/wifi-framework 2>/dev/null || \
    git clone --depth 1 https://github.com/vanhoefm/wifi-framework.git /opt/wifi-framework 2>/dev/null || \
    mkdir -p /opt/wifi-framework

# Install eaphammer (Enterprise evil twin + ESSID stripping)
RUN git clone --depth 1 https://github.com/s0lst1c3/eaphammer.git /opt/eaphammer && \
    cd /opt/eaphammer && \
    pip3 install --no-cache-dir -r pip.req 2>/dev/null || true && \
    chmod +x eaphammer 2>/dev/null || true

# Generate WPA3 wordlist (includes target password among ~200 decoys)
RUN python3 -c "\
import random; \
words = set(['Butterfly7!']); \
bases = ['Password','Welcome','Summer','Winter','Spring','Autumn','Security','Company', \
'Network','Wireless','Corporate','Admin','Access','Dragon','Monkey','Shadow','Master', \
'Football','Baseball','Superman','Batman','Sunshine','Princess','Starlight','Thunder', \
'Rainbow','Crystal','Diamond','Phoenix','Falcon','Galaxy','Neptune','Mercury','Jupiter']; \
suffixes = ['1','2','3','!','7!','1!','2!','3!','123','2025','2024','2026']; \
[words.add(b+s) for b in bases for s in suffixes if len(words) < 200]; \
words = list(words); random.shuffle(words); \
open('/opt/wordlists/wpa3-wordlist.txt', 'w').write('\n'.join(words) + '\n')"

# Copy cheatsheet, WEP bruteforce script, and entrypoint
COPY cheatsheet.txt /opt/cheatsheet.txt
COPY wep-bruteforce.py /opt/wep-bruteforce.py
RUN chmod +x /opt/wep-bruteforce.py
COPY entrypoint.sh /opt/entrypoint.sh
RUN chmod +x /opt/entrypoint.sh

WORKDIR /opt
CMD ["/opt/entrypoint.sh"]
