#!/bin/bash
# vpnctl.sh — connect/disconnect/status for an OpenVPN profile with
# automatic password + TOTP (OTP appended to the password field).
# Secrets live in the macOS Keychain; the OTP is generated on the fly.

set -euo pipefail
export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

RTDIR="${OPENVPN_MENUBAR_HOME:-$HOME/.config/openvpn-menubar}"
CONFIG_FILE="$RTDIR/config.sh"
[ -f "$CONFIG_FILE" ] || { echo "ERROR: no config at $CONFIG_FILE (run install.sh)"; exit 1; }
# shellcheck disable=SC1090
source "$CONFIG_FILE"

: "${VPN_NAME:?config missing VPN_NAME}"
: "${VPN_USERNAME:?config missing VPN_USERNAME}"
: "${VPN_PROFILE:?config missing VPN_PROFILE}"

AUTH="$RTDIR/.auth"
LOG="$RTDIR/vpn.log"
MGMT_HOST="${MGMT_HOST:-127.0.0.1}"
MGMT_PORT="${MGMT_PORT:-7505}"
OPENVPN="${OPENVPN_BIN:-$(command -v openvpn || true)}"
[ -n "$OPENVPN" ] || { echo "ERROR: openvpn not found (brew install openvpn)"; exit 1; }

KC_PASS="${VPN_NAME}-pass"
KC_TOTP="${VPN_NAME}-totp"

mgmt() {
  { printf '%s\n' "$1"; sleep 0.4; printf 'quit\n'; } \
    | nc -w2 "$MGMT_HOST" "$MGMT_PORT" 2>/dev/null || true
}

get_state() {
  if ! pgrep -qf "openvpn --config $VPN_PROFILE"; then
    echo "OFF"; return
  fi
  local out s
  out="$(mgmt state || true)"
  s="$(printf '%s' "$out" | awk -F, '/^[0-9]+,/{v=$2} END{print v}')"
  [ -z "$s" ] && s="CONNECTING"
  echo "$s"
}

cmd_status() { get_state; }

cmd_connect() {
  local st; st="$(get_state)"
  if [ "$st" = "CONNECTED" ] || [ "$st" = "CONNECTING" ]; then
    echo "already $st"; exit 0
  fi

  local pass seed otp
  pass="$(security find-generic-password -a "$VPN_USERNAME" -s "$KC_PASS" -w 2>/dev/null || true)"
  seed="$(security find-generic-password -a "$VPN_USERNAME" -s "$KC_TOTP" -w 2>/dev/null || true)"
  if [ -z "$pass" ] || [ -z "$seed" ]; then
    echo "ERROR: Keychain items missing ($KC_PASS / $KC_TOTP). Run install.sh."; exit 1
  fi

  otp="$(oathtool --totp -b "$seed")"

  umask 077
  printf '%s\n%s\n' "$VPN_USERNAME" "${pass}${otp}" > "$AUTH"
  unset pass seed otp

  sudo -n "$OPENVPN" \
    --config "$VPN_PROFILE" \
    --auth-user-pass "$AUTH" \
    --auth-nocache \
    --management "$MGMT_HOST" "$MGMT_PORT" \
    --daemon \
    --log "$LOG"

  ( sleep 8; rm -f "$AUTH" ) >/dev/null 2>&1 &
  echo "connecting"
}

cmd_setpass() {
  # Update the VPN password in the Keychain. Used when the password expires
  # (rotates ~every 6 months) and connect starts failing with AUTH_FAILED.
  # `security -w` with no value prompts for the new password twice, hidden —
  # the password is never echoed or passed on the command line.
  echo "Update VPN password for '$VPN_USERNAME' (Keychain item: $KC_PASS)"
  echo "Enter the new password when prompted (input hidden)."
  if security add-generic-password -U -a "$VPN_USERNAME" -s "$KC_PASS" -w; then
    echo "Password updated. Try Connect again."
  else
    echo "ERROR: password not updated."
    exit 1
  fi
}

cmd_disconnect() {
  mgmt "signal SIGTERM" >/dev/null 2>&1 || true
  sleep 1
  if pgrep -qf "openvpn --config $VPN_PROFILE"; then
    sudo -n pkill -f "openvpn --config $VPN_PROFILE" 2>/dev/null || true
  fi
  rm -f "$AUTH"
  echo "disconnected"
}

case "${1:-status}" in
  connect)    cmd_connect ;;
  disconnect) cmd_disconnect ;;
  status)     cmd_status ;;
  setpass)    cmd_setpass ;;
  *) echo "usage: vpnctl.sh {connect|disconnect|status|setpass}"; exit 1 ;;
esac
