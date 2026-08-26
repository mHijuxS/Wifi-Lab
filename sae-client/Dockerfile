FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    iproute2 \
    iw \
    wireless-tools \
    net-tools \
    isc-dhcp-client \
    iputils-ping \
    curl \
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

# Build wpa_supplicant 2.10 from source with SAE support
RUN git clone --branch hostap_2_10 https://w1.fi/hostap.git /tmp/hostap && \
    cd /tmp/hostap/wpa_supplicant && \
    cp defconfig .config && \
    echo "CONFIG_LIBNL32=y" >> .config && \
    echo "CONFIG_SAE=y" >> .config && \
    echo "CONFIG_IEEE80211W=y" >> .config && \
    echo "CONFIG_OWE=y" >> .config && \
    make -j$(nproc) && \
    cp wpa_supplicant wpa_cli /usr/sbin/ && \
    rm -rf /tmp/hostap

COPY start-client.sh /start-client.sh
RUN chmod +x /start-client.sh

CMD ["/bin/bash", "/start-client.sh"]
