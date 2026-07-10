#!/usr/bin/env bash
set -euo pipefail

INDEX="/etc/openvpn/easy-rsa/pki/index.txt"
DISABLED="/opt/openvpn-manager/disabled-users.txt"

[[ -f "$INDEX" ]] || exit 0
touch "$DISABLED"

awk '$1=="V" {
  cn=$0
  sub(/^.*\/CN=/, "", cn)
  sub(/\/.*$/, "", cn)
  if (cn != "" && cn != "server") print cn
}' "$INDEX" | sort -u | while read -r cn; do
  if grep -Fxq "$cn" "$DISABLED"; then
    echo "$cn DISABLED"
  else
    echo "$cn ACTIVE"
  fi
done
