#!/usr/bin/env bash
set -euo pipefail

DISABLED_FILE="/opt/openvpn-manager/disabled-users.txt"
CN="${common_name:-}"

if [[ -z "$CN" ]]; then
  exit 1
fi

if grep -Fxq "$CN" "$DISABLED_FILE" 2>/dev/null; then
  logger -t openvpn-manager "disabled user blocked: $CN"
  exit 1
fi

exit 0
