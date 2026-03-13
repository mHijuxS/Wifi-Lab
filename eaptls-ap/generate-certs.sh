#!/bin/bash
set -e
CERT_DIR="/etc/freeradius/3.0/certs"
CLIENT_DIR="/shared-certs"
mkdir -p "$CERT_DIR" "$CLIENT_DIR"

# Generate CA
openssl req -new -x509 -keyout "$CERT_DIR/ca.key" -out "$CERT_DIR/ca.pem" \
    -days 3650 -nodes -subj "/C=US/ST=Corp/L=Corp/O=CorpNet/CN=CorpNet-TLS-CA"

# Generate server cert
openssl req -new -keyout "$CERT_DIR/server.key" -out "$CERT_DIR/server.csr" \
    -nodes -subj "/C=US/ST=Corp/L=Corp/O=CorpNet/CN=radius-tls.corpnet.local"
openssl x509 -req -in "$CERT_DIR/server.csr" -CA "$CERT_DIR/ca.pem" \
    -CAkey "$CERT_DIR/ca.key" -CAcreateserial -out "$CERT_DIR/server.pem" -days 3650

# Generate client cert (for eaptls-client container)
openssl req -new -keyout "$CLIENT_DIR/client.key" -out "$CLIENT_DIR/client.csr" \
    -nodes -subj "/C=US/ST=Corp/L=Corp/O=CorpNet/CN=laptop.corpnet.local"
openssl x509 -req -in "$CLIENT_DIR/client.csr" -CA "$CERT_DIR/ca.pem" \
    -CAkey "$CERT_DIR/ca.key" -CAcreateserial -out "$CLIENT_DIR/client.pem" -days 3650

# Copy CA cert for client
cp "$CERT_DIR/ca.pem" "$CLIENT_DIR/ca.pem"

# Generate DH params
openssl dhparam -out "$CERT_DIR/dh" 1024

# Set permissions
chmod 640 "$CERT_DIR"/*.key "$CERT_DIR"/*.pem
chown root:freerad "$CERT_DIR"/*.key "$CERT_DIR"/*.pem "$CERT_DIR"/dh 2>/dev/null || true

echo "[CERTS] EAP-TLS certificates generated"
echo "[CERTS] Client certs exported to $CLIENT_DIR"
