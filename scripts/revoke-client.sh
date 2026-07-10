#!/usr/bin/env bash
set -euo pipefail

CLIENT="${1:-}"
if [[ -z "$CLIENT" ]]; then
  echo "Usage: $0 client_name"
  exit 1
fi

EASYRSA_DIR="/etc/openvpn/easy-rsa"
DISABLED="/opt/openvpn-manager/disabled-users.txt"

cd "$EASYRSA_DIR"

cp -a pki/index.txt "pki/index.txt.bak.$(date +%Y%m%d-%H%M%S)" 2>/dev/null || true

if grep -q "^V.*\/CN=${CLIENT}$" pki/index.txt 2>/dev/null; then
  ./easyrsa --batch revoke "$CLIENT"
  ./easyrsa gen-crl
  cp -f pki/crl.pem /etc/openvpn/server/crl.pem
  chmod 644 /etc/openvpn/server/crl.pem
fi

grep -v "/CN=${CLIENT}$" pki/index.txt > pki/index.txt.tmp || true
mv pki/index.txt.tmp pki/index.txt

rm -f "pki/issued/${CLIENT}.crt"
rm -f "pki/private/${CLIENT}.key"
rm -f "pki/reqs/${CLIENT}.req"
rm -f "/etc/openvpn/client-configs/files/${CLIENT}.ovpn"
rm -f "/opt/openvpn-manager/configs/${CLIENT}.ovpn"
rm -f "/etc/openvpn/ccd/${CLIENT}"

touch "$DISABLED"
grep -Fxv "$CLIENT" "$DISABLED" > "${DISABLED}.tmp" || true
mv "${DISABLED}.tmp" "$DISABLED"

echo "Revoked and removed from manager: $CLIENT"
