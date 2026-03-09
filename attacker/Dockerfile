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
    xfce4 \
    xfce4-terminal \
    dbus-x11 \
    && rm -rf /var/lib/apt/lists/*

# Configure SSH
RUN mkdir -p /var/run/sshd && \
    echo 'root:toor' | chpasswd && \
    sed -i 's/#PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config && \
    sed -i 's/#PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config

# Configure xrdp to use xfce4
RUN echo "xfce4-session" > /root/.xsession && \
    sed -i 's/^port=.*/port=3389/' /etc/xrdp/xrdp.ini && \
    printf '#!/bin/sh\nunset DBUS_SESSION_BUS_ADDRESS\nexec xfce4-session\n' > /etc/xrdp/startwm.sh && \
    chmod +x /etc/xrdp/startwm.sh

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

# Copy cheatsheet and entrypoint
COPY cheatsheet.txt /opt/cheatsheet.txt
COPY entrypoint.sh /opt/entrypoint.sh
RUN chmod +x /opt/entrypoint.sh

WORKDIR /opt
CMD ["/opt/entrypoint.sh"]
