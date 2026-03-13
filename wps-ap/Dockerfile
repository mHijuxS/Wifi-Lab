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
    python3 \
    && rm -rf /var/lib/apt/lists/*

# Build hostapd 2.10 from source with WPS + internal EAP server
RUN git clone --branch hostap_2_10 https://w1.fi/hostap.git /tmp/hostap

# Patch: don't disconnect STAs when assoc response isn't ACKed.
# mac80211_hwsim monitor-mode clients (reaver) don't generate MAC-layer ACKs,
# causing hostapd to remove the STA right after association — breaking WPS.
COPY no-ack-disconnect.patch /tmp/no-ack-disconnect.patch
RUN python3 /tmp/no-ack-disconnect.patch /tmp/hostap/src/ap/ieee802_11.c

RUN cd /tmp/hostap/hostapd && \
    cp defconfig .config && \
    echo "CONFIG_LIBNL32=y" >> .config && \
    echo "CONFIG_WPS=y" >> .config && \
    echo "CONFIG_WPS2=y" >> .config && \
    make -j$(nproc) && \
    cp hostapd hostapd_cli /usr/sbin/ && \
    rm -rf /tmp/hostap

COPY hostapd.conf /etc/hostapd/hostapd.conf
COPY dnsmasq.conf /etc/dnsmasq.conf
COPY start-ap.sh /start-ap.sh
RUN chmod +x /start-ap.sh

CMD ["/bin/bash", "/start-ap.sh"]
