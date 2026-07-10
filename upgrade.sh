#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run as root"
  exit 1
fi

mkdir -p /opt/openvpn-manager/{scripts,web,configs,backups}
cp -f scripts/*.sh /opt/openvpn-manager/scripts/
cp -f web/openvpn-manager.go /opt/openvpn-manager/web/openvpn-manager.go
chmod +x /opt/openvpn-manager/scripts/*.sh

if ! grep -q '^script-security 2' /etc/openvpn/server/server.conf; then
  cat >> /etc/openvpn/server/server.conf <<'EOS'

script-security 2
client-connect /opt/openvpn-manager/scripts/client-connect-check.sh
EOS
fi

sed -i 's|^status /var/log/openvpn-status.log.*|status /var/log/openvpn-status.log 10|' /etc/openvpn/server/server.conf

cd /opt/openvpn-manager/web
go build -o /opt/openvpn-manager/openvpn-manager openvpn-manager.go

systemctl daemon-reload
systemctl restart openvpn-server@server
systemctl restart openvpn-manager
systemctl status openvpn-manager --no-pager
