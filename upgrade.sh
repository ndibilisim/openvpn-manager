#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="/opt/openvpn-manager"
trap 'echo "ERROR: upgrade failed at line $LINENO" >&2' ERR

if [[ $EUID -ne 0 ]]; then
  echo "Run as root"
  exit 1
fi

for f in "$SCRIPT_DIR/web/openvpn-manager.go" "$SCRIPT_DIR/scripts/create-client.sh" "$SCRIPT_DIR/systemd/openvpn-manager.service"; do
  if [[ ! -f "$f" ]]; then
    echo "Missing required file: $f"
    exit 1
  fi
done

mkdir -p "$APP_DIR"/{scripts,web,configs,backups}
cp -f "$SCRIPT_DIR/scripts/"*.sh "$APP_DIR/scripts/"
cp -f "$SCRIPT_DIR/web/openvpn-manager.go" "$APP_DIR/web/openvpn-manager.go"
cp -f "$SCRIPT_DIR/systemd/openvpn-manager.service" /etc/systemd/system/openvpn-manager.service
chmod +x "$APP_DIR/scripts/"*.sh

touch "$APP_DIR/disabled-users.txt"
chmod 600 "$APP_DIR/disabled-users.txt"

if [[ -f /etc/openvpn/server/server.conf ]]; then
  if ! grep -q '^script-security 2' /etc/openvpn/server/server.conf; then
    cat >> /etc/openvpn/server/server.conf <<'EOS'

script-security 2
client-connect /opt/openvpn-manager/scripts/client-connect-check.sh
EOS
  fi
  sed -i 's|^status /var/log/openvpn-status.log.*|status /var/log/openvpn-status.log 10|' /etc/openvpn/server/server.conf
fi

cd "$APP_DIR/web"
go build -o "$APP_DIR/openvpn-manager" openvpn-manager.go

systemctl daemon-reload
systemctl restart openvpn-server@server 2>/dev/null || true
systemctl restart openvpn-manager
systemctl status openvpn-manager --no-pager
