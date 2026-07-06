#!/bin/bash
# import-totp.sh <qr-image> — read a TOTP QR and store its seed in the Keychain.
# Tries zbar first, then falls back to the CoreImage Swift decoder (more robust
# on small/tight-cropped screenshots). The seed is never printed.

set -euo pipefail
export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin"

RTDIR="${OPENVPN_MENUBAR_HOME:-$HOME/.config/openvpn-menubar}"
CONFIG_FILE="$RTDIR/config.sh"
[ -f "$CONFIG_FILE" ] || { echo "ERROR: no config at $CONFIG_FILE (run install.sh)"; exit 1; }
# shellcheck disable=SC1090
source "$CONFIG_FILE"

: "${VPN_NAME:?}"; : "${VPN_USERNAME:?}"
KC_TOTP="${VPN_NAME}-totp"
SELFDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

img="${1:-}"
[ -z "$img" ] && { echo "usage: import-totp.sh /path/to/qr.png"; exit 1; }
[ -f "$img" ] || { echo "ERROR: file not found: $img"; exit 1; }

store_secret() { # $1 = secret
  security add-generic-password -U -a "$VPN_USERNAME" -s "$KC_TOTP" -w "$1"
}

# --- try zbar ---
if command -v zbarimg >/dev/null 2>&1; then
  uri="$(zbarimg -q --raw "$img" 2>/dev/null || true)"
  if [ -n "$uri" ]; then
    case "$uri" in
      otpauth-migration://*)
        echo "ERROR: multi-account export QR. Export the SINGLE account instead."; exit 1 ;;
    esac
    secret="$(printf '%s' "$uri" | sed -n 's/.*[?&]secret=\([A-Za-z2-7=]*\).*/\1/p')"
    if [ -n "$secret" ]; then
      store_secret "$secret"; unset secret uri
      echo "OK: seed stored in Keychain (service=$KC_TOTP)"; exit 0
    fi
  fi
fi

# --- fallback: CoreImage decoder ---
if command -v swift >/dev/null 2>&1 && [ -f "$SELFDIR/qrimport.swift" ]; then
  swift "$SELFDIR/qrimport.swift" "$img" "$VPN_USERNAME" "$KC_TOTP"
  exit $?
fi

echo "ERROR: could not decode QR (install zbar or Xcode command line tools for swift)"
exit 1
