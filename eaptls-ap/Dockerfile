FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    hostapd \
    freeradius \
    freeradius-utils \
    dnsmasq \
    iproute2 \
    iw \
    wireless-tools \
    net-tools \
    iptables \
    procps \
    rfkill \
    kmod \
    openssl \
    bash \
    && rm -rf /var/lib/apt/lists/*

COPY hostapd.conf /etc/hostapd/hostapd.conf
COPY dnsmasq.conf /etc/dnsmasq.conf
COPY generate-certs.sh /generate-certs.sh
COPY eap.conf /etc/freeradius/3.0/mods-available/eap
COPY start-ap.sh /start-ap.sh
RUN chmod +x /start-ap.sh /generate-certs.sh

# Generate full PKI (CA + server + client certs)
RUN /generate-certs.sh

# FreeRADIUS clients config (require_message_authenticator=no for hostapd compat)
RUN printf 'client localhost {\n\tipaddr = 127.0.0.1\n\tsecret = testing123\n\trequire_message_authenticator = no\n}\n' > /etc/freeradius/3.0/clients.conf

# EAP-TLS: no user entries needed — EAP module handles cert validation
# Clear the users file so it doesn't interfere with EAP Auth-Type
RUN printf '' > /etc/freeradius/3.0/users

CMD ["/bin/bash", "/start-ap.sh"]
