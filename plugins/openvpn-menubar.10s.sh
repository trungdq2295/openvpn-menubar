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

state="$("$CTL" status 2>/dev/null || echo OFF)"

case "$state" in
  CONNECTED)
    echo ":lock.fill: | sfcolor=#22c55e"
    echo "---"
    echo "$NAME — Connected | color=#22c55e"
    echo "Disconnect | bash=$CTL param1=disconnect terminal=false refresh=true"
    ;;
  OFF|EXITING)
    echo ":lock.open: | sfcolor=#9ca3af"
    echo "---"
    echo "$NAME — Off | color=#9ca3af"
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
echo "Refresh | refresh=true"
