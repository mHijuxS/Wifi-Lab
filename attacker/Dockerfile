FROM kalilinux/kali-rolling

# Install WiFi hacking toolkit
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
    && rm -rf /var/lib/apt/lists/*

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

# Copy cheatsheet and entrypoint
COPY cheatsheet.txt /opt/cheatsheet.txt
COPY entrypoint.sh /opt/entrypoint.sh
RUN chmod +x /opt/entrypoint.sh

WORKDIR /opt
CMD ["/opt/entrypoint.sh"]
