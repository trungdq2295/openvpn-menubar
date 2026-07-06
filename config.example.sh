# openvpn-menubar config — copy to ~/.config/openvpn-menubar/config.sh
# (the installer writes this for you; edit by hand only if you know what you're doing)

# Short label for this VPN. Also namespaces the Keychain items:
#   <VPN_NAME>-pass  and  <VPN_NAME>-totp
VPN_NAME="myvpn"

# Your VPN account/login name.
VPN_USERNAME=""

# Absolute path to your OpenVPN profile (.ovpn). The installer copies your
# profile into the runtime dir and points here.
VPN_PROFILE="$HOME/.config/openvpn-menubar/profile.ovpn"

# Absolute path to vpnctl.sh in your cloned repo (installer fills this in).
VPNCTL="$HOME/openvpn-menubar/vpnctl.sh"

# Leave empty to auto-detect `openvpn` on PATH; or pin an absolute path.
OPENVPN_BIN=""

# OpenVPN management socket (local control channel). Change only on conflict.
MGMT_HOST="127.0.0.1"
MGMT_PORT="7505"

# How the server expects the OTP:
#   append  -> password and OTP concatenated in the password field (default)
#   suffix  -> same as append (alias)
# (Only "append" is implemented for now.)
OTP_MODE="append"
