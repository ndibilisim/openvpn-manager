#!/usr/bin/env bash
set -euo pipefail

CLIENT="${1:-}"
DISABLED="/opt/openvpn-manager/disabled-users.txt"

[[ -n "$CLIENT" ]] || exit 1
touch "$DISABLED"

grep -Fxq "$CLIENT" "$DISABLED" || echo "$CLIENT" >> "$DISABLED"

echo "Disabled: $CLIENT"
