#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run as root"
  exit 1
fi

echo "This will remove only NDI OpenVPN Manager. OpenVPN server and users will remain."
read -rp "Continue? [y/N]: " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
  exit 0
fi

systemctl disable --now openvpn-manager 2>/dev/null || true
rm -f /etc/systemd/system/openvpn-manager.service
rm -f /etc/openvpn-manager.env
rm -f /opt/openvpn-manager/openvpn-manager
rm -rf /opt/openvpn-manager/web
systemctl daemon-reload

echo "NDI OpenVPN Manager removed. OpenVPN was not changed."
