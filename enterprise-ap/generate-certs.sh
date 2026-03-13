#!/bin/bash
set -e
CERT_DIR="/etc/freeradius/3.0/certs"
mkdir -p "$CERT_DIR"

# Generate CA key and cert
openssl req -new -x509 -keyout "$CERT_DIR/ca.key" -out "$CERT_DIR/ca.pem" \
    -days 3650 -nodes -subj "/C=US/ST=Corp/L=Corp/O=CorpNet/CN=CorpNet-CA"

# Generate server key and CSR
openssl req -new -keyout "$CERT_DIR/server.key" -out "$CERT_DIR/server.csr" \
    -nodes -subj "/C=US/ST=Corp/L=Corp/O=CorpNet/CN=radius.corpnet.local"

# Sign server cert with CA
openssl x509 -req -in "$CERT_DIR/server.csr" -CA "$CERT_DIR/ca.pem" \
    -CAkey "$CERT_DIR/ca.key" -CAcreateserial -out "$CERT_DIR/server.pem" -days 3650

# Generate DH params (small for lab speed)
openssl dhparam -out "$CERT_DIR/dh" 1024

# Set permissions
chmod 640 "$CERT_DIR"/*.key "$CERT_DIR"/*.pem
chown root:freerad "$CERT_DIR"/*.key "$CERT_DIR"/*.pem "$CERT_DIR"/dh

echo "[CERTS] Enterprise AP certificates generated in $CERT_DIR"
