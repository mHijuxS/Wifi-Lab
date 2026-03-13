FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    wpasupplicant \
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
    && rm -rf /var/lib/apt/lists/*

# Client certs will be mounted from eaptls-ap volume
RUN mkdir -p /etc/certs

COPY start-client.sh /start-client.sh
RUN chmod +x /start-client.sh

CMD ["/bin/bash", "/start-client.sh"]
