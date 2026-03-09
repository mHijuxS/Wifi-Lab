FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    hostapd \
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
    && rm -rf /var/lib/apt/lists/*

COPY hostapd.conf /etc/hostapd/hostapd.conf
COPY dnsmasq.conf /etc/dnsmasq.conf
COPY start-ap.sh /start-ap.sh
RUN chmod +x /start-ap.sh

CMD ["/bin/bash", "/start-ap.sh"]
