#!/bin/bash
# uninstall.sh — remove openvpn-menubar for one VPN name.
# Leaves Homebrew packages and SwiftBar installed.

set -euo pipefail
RTDIR="$HOME/.config/openvpn-menubar"
read -r -p "VPN short name to remove [myvpn]: " VPN_NAME
VPN_NAME="${VPN_NAME:-myvpn}"
read -r -p "VPN username (for Keychain removal): " VPN_USERNAME

# stop if running
[ -f "$RTDIR/config.sh" ] && bash "$(dirname "$0")/vpnctl.sh" disconnect 2>/dev/null || true

security delete-generic-password -a "$VPN_USERNAME" -s "${VPN_NAME}-pass" 2>/dev/null && echo "removed password" || true
security delete-generic-password -a "$VPN_USERNAME" -s "${VPN_NAME}-totp" 2>/dev/null && echo "removed seed" || true
sudo rm -f "/etc/sudoers.d/openvpn-menubar-$VPN_NAME" && echo "removed sudoers" || true

PLUGDIR="$(defaults read com.ameba.SwiftBar PluginDirectory 2>/dev/null || true)"
[ -n "$PLUGDIR" ] && rm -f "$PLUGDIR/openvpn-menubar.10s.sh" 2>/dev/null || true

echo "Config/profile left at $RTDIR (delete manually if you want: rm -rf $RTDIR)"
