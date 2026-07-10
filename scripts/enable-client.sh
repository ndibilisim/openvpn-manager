#!/usr/bin/env bash
set -euo pipefail

CLIENT="${1:-}"
DISABLED="/opt/openvpn-manager/disabled-users.txt"

[[ -n "$CLIENT" ]] || exit 1
touch "$DISABLED"

grep -Fxv "$CLIENT" "$DISABLED" > "${DISABLED}.tmp" || true
mv "${DISABLED}.tmp" "$DISABLED"

echo "Enabled: $CLIENT"
