FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    dnsmasq \
    iproute2 \
    iw \
    wireless-tools \
    net-tools \
    iptables \
    procps \
    rfkill \
    kmod \
    bash \
    build-essential \
    git \
    libssl-dev \
    libnl-3-dev \
    libnl-genl-3-dev \
    pkg-config \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Build hostapd 2.10 from source with OWE + MFP support
RUN git clone --branch hostap_2_10 https://w1.fi/hostap.git /tmp/hostap && \
    cd /tmp/hostap/hostapd && \
    cp defconfig .config && \
    echo "CONFIG_LIBNL32=y" >> .config && \
    echo "CONFIG_OWE=y" >> .config && \
    echo "CONFIG_IEEE80211W=y" >> .config && \
    echo "CONFIG_SAE=y" >> .config && \
    make -j$(nproc) && \
    cp hostapd hostapd_cli /usr/sbin/ && \
    rm -rf /tmp/hostap

COPY hostapd.conf /etc/hostapd/hostapd.conf
COPY dnsmasq.conf /etc/dnsmasq.conf
COPY start-ap.sh /start-ap.sh
RUN chmod +x /start-ap.sh

CMD ["/bin/bash", "/start-ap.sh"]
