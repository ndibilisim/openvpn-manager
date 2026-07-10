#!/usr/bin/env bash
set -euo pipefail

CLIENT="${1:-}"
if [[ -z "$CLIENT" ]]; then
  echo "Usage: $0 client_name"
  exit 1
fi

if [[ ! "$CLIENT" =~ ^[a-zA-Z0-9._-]+$ ]]; then
  echo "Invalid client name"
  exit 1
fi

EASYRSA_DIR="/etc/openvpn/easy-rsa"
OUTPUT_DIR="/etc/openvpn/client-configs/files"
DISABLED="/opt/openvpn-manager/disabled-users.txt"
PUBLIC_IP="$(curl -4 -s https://ifconfig.me || curl -4 -s https://api.ipify.org)"
VPN_PORT="443"
VPN_PROTO="tcp"

mkdir -p "$OUTPUT_DIR"
touch "$DISABLED"

cd "$EASYRSA_DIR"

if grep -q "/CN=${CLIENT}$" pki/index.txt 2>/dev/null; then
  if grep -q "^V.*\/CN=${CLIENT}$" pki/index.txt; then
    :
  else
    cp -a pki/index.txt "pki/index.txt.bak.$(date +%Y%m%d-%H%M%S)"
    grep -v "/CN=${CLIENT}$" pki/index.txt > pki/index.txt.tmp
    mv pki/index.txt.tmp pki/index.txt
  fi
fi

if [[ ! -f "pki/issued/${CLIENT}.crt" || ! -f "pki/private/${CLIENT}.key" ]]; then
  ./easyrsa build-client-full "$CLIENT" nopass
fi

grep -Fxv "$CLIENT" "$DISABLED" > "${DISABLED}.tmp" || true
mv "${DISABLED}.tmp" "$DISABLED"

cat > "${OUTPUT_DIR}/${CLIENT}.ovpn" <<EOFCLIENT
client
dev tun
proto ${VPN_PROTO}
remote ${PUBLIC_IP} ${VPN_PORT}
resolv-retry infinite
nobind
persist-key
persist-tun
remote-cert-tls server
auth SHA256
data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305
data-ciphers-fallback AES-256-GCM
verb 3

<ca>
$(cat "$EASYRSA_DIR/pki/ca.crt")
</ca>

<cert>
$(awk '/BEGIN CERTIFICATE/,/END CERTIFICATE/' "$EASYRSA_DIR/pki/issued/${CLIENT}.crt")
</cert>

<key>
$(cat "$EASYRSA_DIR/pki/private/${CLIENT}.key")
</key>

<tls-crypt>
$(cat /etc/openvpn/server/tls-crypt.key)
</tls-crypt>
EOFCLIENT

chmod 600 "${OUTPUT_DIR}/${CLIENT}.ovpn"
cp -f "${OUTPUT_DIR}/${CLIENT}.ovpn" "/opt/openvpn-manager/configs/${CLIENT}.ovpn"

echo "Created: ${OUTPUT_DIR}/${CLIENT}.ovpn"
