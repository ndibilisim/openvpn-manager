#!/usr/bin/env bash
set -euo pipefail

VPN_PORT="443"
VPN_PROTO="tcp"
VPN_NET="10.8.0.0"
VPN_MASK="255.255.255.0"
VPN_CIDR="10.8.0.0/24"

if [[ $EUID -ne 0 ]]; then
  echo "Run as root"
  exit 1
fi

if ! grep -q 'Rocky Linux' /etc/os-release || ! grep -q 'VERSION_ID="10' /etc/os-release; then
  echo "This installer is intended for Rocky Linux 10."
  cat /etc/os-release
  exit 1
fi

read -rp "Web admin username [admin]: " WEB_USER
WEB_USER="${WEB_USER:-admin}"
read -rsp "Web admin password: " WEB_PASS
echo
if [[ -z "$WEB_PASS" ]]; then
  echo "Password cannot be empty"
  exit 1
fi
read -rp "Initial VPN client name [admin]: " INITIAL_CLIENT
INITIAL_CLIENT="${INITIAL_CLIENT:-admin}"

PUBLIC_IP="$(curl -4 -s https://ifconfig.me || curl -4 -s https://api.ipify.org || true)"
WAN_IFACE="$(ip route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="dev") print $(i+1)}' | head -1)"

if [[ -z "$PUBLIC_IP" || -z "$WAN_IFACE" ]]; then
  echo "Could not detect public IP or WAN interface"
  exit 1
fi

echo "Public IP: $PUBLIC_IP"
echo "WAN iface: $WAN_IFACE"

dnf -y install epel-release
dnf -y install openvpn easy-rsa nftables openssl curl tar policycoreutils-python-utils golang

systemctl disable --now firewalld 2>/dev/null || true
setenforce 0 2>/dev/null || true
sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config

timedatectl set-ntp true || true

mkdir -p /etc/openvpn/server /etc/openvpn/ccd /etc/openvpn/client-configs/files
mkdir -p /opt/openvpn-manager/{scripts,configs,backups,web}
touch /opt/openvpn-manager/disabled-users.txt
chmod 600 /opt/openvpn-manager/disabled-users.txt

EASYRSA_SRC="$(dirname "$(rpm -ql easy-rsa | grep '/easyrsa$' | head -1)")"
EASYRSA_DIR="/etc/openvpn/easy-rsa"

if [[ -z "$EASYRSA_SRC" || ! -x "$EASYRSA_SRC/easyrsa" ]]; then
  echo "EasyRSA path not found"
  rpm -ql easy-rsa
  exit 1
fi

if [[ ! -d "$EASYRSA_DIR/pki" ]]; then
  rm -rf "$EASYRSA_DIR"
  cp -a "$EASYRSA_SRC" "$EASYRSA_DIR"
  cd "$EASYRSA_DIR"
  cat > vars <<'EOVARS'
set_var EASYRSA_REQ_COUNTRY    "TR"
set_var EASYRSA_REQ_PROVINCE   "Istanbul"
set_var EASYRSA_REQ_CITY       "Istanbul"
set_var EASYRSA_REQ_ORG        "NDI Bilisim"
set_var EASYRSA_REQ_EMAIL      "admin@example.com"
set_var EASYRSA_REQ_OU         "OpenVPN"
set_var EASYRSA_ALGO           "ec"
set_var EASYRSA_DIGEST         "sha256"
set_var EASYRSA_CURVE          "secp384r1"
set_var EASYRSA_BATCH          "yes"
EOVARS
  ./easyrsa init-pki
  ./easyrsa build-ca nopass
  ./easyrsa build-server-full server nopass
  ./easyrsa gen-crl
fi

if [[ ! -f /etc/openvpn/server/tls-crypt.key ]]; then
  openvpn --genkey secret /etc/openvpn/server/tls-crypt.key
fi

cd "$EASYRSA_DIR"
cp -f pki/ca.crt /etc/openvpn/server/ca.crt
cp -f pki/issued/server.crt /etc/openvpn/server/server.crt
cp -f pki/private/server.key /etc/openvpn/server/server.key
cp -f pki/crl.pem /etc/openvpn/server/crl.pem
chmod 600 /etc/openvpn/server/server.key /etc/openvpn/server/tls-crypt.key
chmod 644 /etc/openvpn/server/crl.pem

cp -f scripts/*.sh /opt/openvpn-manager/scripts/
cp -f web/openvpn-manager.go /opt/openvpn-manager/web/openvpn-manager.go
chmod +x /opt/openvpn-manager/scripts/*.sh

cat > /etc/openvpn/server/server.conf <<EOSERVER
port ${VPN_PORT}
proto ${VPN_PROTO}
dev tun
user nobody
group nobody
persist-key
persist-tun
topology subnet
server ${VPN_NET} ${VPN_MASK}
ca /etc/openvpn/server/ca.crt
cert /etc/openvpn/server/server.crt
key /etc/openvpn/server/server.key
crl-verify /etc/openvpn/server/crl.pem
tls-crypt /etc/openvpn/server/tls-crypt.key
dh none
ecdh-curve secp384r1
tls-version-min 1.2
remote-cert-tls client
verify-client-cert require
data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305
data-ciphers-fallback AES-256-GCM
auth SHA256
keepalive 10 120
push "redirect-gateway def1 bypass-dhcp"
push "dhcp-option DNS 1.1.1.1"
push "dhcp-option DNS 8.8.8.8"
status /var/log/openvpn-status.log 10
log-append /var/log/openvpn.log
verb 3
client-config-dir /etc/openvpn/ccd
script-security 2
client-connect /opt/openvpn-manager/scripts/client-connect-check.sh
EOSERVER

cat > /etc/sysctl.d/99-openvpn.conf <<'EOSYSCTL'
net.ipv4.ip_forward = 1
EOSYSCTL
sysctl --system

cat > /etc/sysconfig/nftables.conf <<EONFT
flush ruleset

table ip openvpn_nat {
  chain postrouting {
    type nat hook postrouting priority srcnat; policy accept;
    ip saddr ${VPN_CIDR} oifname "${WAN_IFACE}" masquerade
  }
}
EONFT
systemctl enable --now nftables
nft -f /etc/sysconfig/nftables.conf

cat > /etc/openvpn-manager.env <<EOFENV
OVPN_UI_USER=${WEB_USER}
OVPN_UI_PASS=${WEB_PASS}
EOFENV
chmod 600 /etc/openvpn-manager.env

cp -f systemd/openvpn-manager.service /etc/systemd/system/openvpn-manager.service

cd /opt/openvpn-manager/web
go build -o /opt/openvpn-manager/openvpn-manager openvpn-manager.go

systemctl daemon-reload
systemctl enable --now openvpn-server@server
systemctl restart openvpn-server@server

/opt/openvpn-manager/scripts/create-client.sh "$INITIAL_CLIENT"

systemctl enable --now openvpn-manager
systemctl restart openvpn-manager

echo
echo "DONE"
echo "Web UI: http://${PUBLIC_IP}/"
echo "Initial client config: /etc/openvpn/client-configs/files/${INITIAL_CLIENT}.ovpn"
echo
echo "Recommended AWS Security Group:"
echo "TCP 22  your IP /32"
echo "TCP 80  your IP /32"
echo "TCP 443 VPN users/source ranges"
