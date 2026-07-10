#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run as root"
  exit 1
fi

echo "Choose uninstall mode:"
echo "1) Remove only NDI OpenVPN Manager. OpenVPN server and users remain."
echo "2) Remove NDI OpenVPN Manager AND OpenVPN server/users/configs."
read -rp "Selection [1/2, default 1]: " MODE
MODE="${MODE:-1}"

if [[ "$MODE" != "1" && "$MODE" != "2" ]]; then
  echo "Invalid selection"
  exit 1
fi

if [[ "$MODE" == "2" ]]; then
  echo "WARNING: This removes OpenVPN server config, PKI, client configs and manager files."
fi

read -rp "Continue? [y/N]: " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
  exit 0
fi

systemctl disable --now openvpn-manager 2>/dev/null || true
rm -f /etc/systemd/system/openvpn-manager.service
rm -f /etc/openvpn-manager.env
rm -f /opt/openvpn-manager/openvpn-manager
rm -rf /opt/openvpn-manager/web

if [[ "$MODE" == "2" ]]; then
  systemctl disable --now openvpn-server@server 2>/dev/null || true
  rm -rf /etc/openvpn/easy-rsa
  rm -rf /etc/openvpn/server
  rm -rf /etc/openvpn/client-configs
  rm -rf /etc/openvpn/ccd
  rm -f /etc/sysctl.d/99-openvpn.conf
  rm -rf /opt/openvpn-manager
  sysctl --system >/dev/null 2>&1 || true
fi

systemctl daemon-reload

echo "Uninstall completed."
