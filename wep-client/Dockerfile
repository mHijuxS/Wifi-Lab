FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    wpasupplicant \
    iproute2 \
    iw \
    wireless-tools \
    net-tools \
    isc-dhcp-client \
    iputils-ping \
    iputils-arping \
    curl \
    procps \
    rfkill \
    kmod \
    bash \
    && rm -rf /var/lib/apt/lists/*

COPY start-client.sh /start-client.sh
RUN chmod +x /start-client.sh

CMD ["/bin/bash", "/start-client.sh"]
