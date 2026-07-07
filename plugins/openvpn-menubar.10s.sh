#!/bin/bash
# SwiftBar plugin — OpenVPN menu bar control.
# Reads config from ~/.config/openvpn-menubar/config.sh to find vpnctl.sh.
# <bitbar.title>OpenVPN Menu Bar</bitbar.title>
# <bitbar.desc>Connect/disconnect OpenVPN with auto password+OTP</bitbar.desc>
# <bitbar.author>openvpn-menubar</bitbar.author>

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin"

CONFIG_FILE="${OPENVPN_MENUBAR_HOME:-$HOME/.config/openvpn-menubar}/config.sh"
if [ ! -f "$CONFIG_FILE" ]; then
  echo ":exclamationmark.triangle: | sfcolor=#ef4444"
  echo "---"
  echo "openvpn-menubar not configured | color=#ef4444"
  echo "Run install.sh"
  exit 0
fi
# shellcheck disable=SC1090
source "$CONFIG_FILE"
CTL="${VPNCTL:?config missing VPNCTL}"
NAME="${VPN_NAME:-VPN}"
LOG="${OPENVPN_MENUBAR_HOME:-$HOME/.config/openvpn-menubar}/vpn.log"

state="$("$CTL" status 2>/dev/null || echo OFF)"

# If the last connect attempt failed authentication, the password has probably
# expired (it rotates ~every 6 months). Detect it so we can nudge the user.
auth_failed=0
if [ "$state" = "OFF" ] || [ "$state" = "EXITING" ]; then
  if [ -f "$LOG" ] && tail -n 40 "$LOG" 2>/dev/null | grep -q "AUTH_FAILED"; then
    auth_failed=1
  fi
fi

case "$state" in
  CONNECTED)
    echo ":lock.fill: | sfcolor=#22c55e"
    echo "---"
    echo "$NAME — Connected | color=#22c55e"
    echo "Disconnect | bash=$CTL param1=disconnect terminal=false refresh=true"
    ;;
  OFF|EXITING)
    if [ "$auth_failed" = "1" ]; then
      echo ":lock.trianglebadge.exclamationmark: | sfcolor=#ef4444"
    else
      echo ":lock.open: | sfcolor=#9ca3af"
    fi
    echo "---"
    if [ "$auth_failed" = "1" ]; then
      echo "$NAME — Auth failed (password expired?) | color=#ef4444"
      echo "Update password… | bash=$CTL param1=setpass terminal=true refresh=true"
    else
      echo "$NAME — Off | color=#9ca3af"
    fi
    echo "Connect | bash=$CTL param1=connect terminal=false refresh=true"
    ;;
  *)
    echo ":hourglass: | sfcolor=#f59e0b"
    echo "---"
    echo "$NAME — $state | color=#f59e0b"
    echo "Cancel / Disconnect | bash=$CTL param1=disconnect terminal=false refresh=true"
    ;;
esac

echo "---"
echo "Update password… | bash=$CTL param1=setpass terminal=true refresh=true"
echo "Refresh | refresh=true"
