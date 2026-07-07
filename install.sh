#!/bin/bash
# install.sh — set up openvpn-menubar on macOS.
# Installs deps, stores your VPN password + TOTP seed in the Keychain, writes a
# pinned passwordless-sudo rule for the one openvpn command, and wires up the
# SwiftBar menu bar plugin. Re-runnable (idempotent-ish).

set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RTDIR="$HOME/.config/openvpn-menubar"
BOLD=$'\033[1m'; DIM=$'\033[2m'; GRN=$'\033[32m'; YEL=$'\033[33m'; RED=$'\033[31m'; RST=$'\033[0m'
say()  { printf '%s\n' "${BOLD}▶ $*${RST}"; }
ok()   { printf '%s\n' "${GRN}  ✓ $*${RST}"; }
warn() { printf '%s\n' "${YEL}  ! $*${RST}"; }
die()  { printf '%s\n' "${RED}  ✗ $*${RST}"; exit 1; }

[ "$(uname)" = "Darwin" ] || die "macOS only for now."

# ---------------------------------------------------------------------------
say "1/7  Dependencies (Homebrew)"
command -v brew >/dev/null || die "Homebrew not found. Install from https://brew.sh first."
for f in openvpn oath-toolkit; do
  brew list "$f" >/dev/null 2>&1 && ok "$f" || { brew install "$f" && ok "$f installed"; }
done
# optional QR helpers (Swift/CoreImage fallback covers decoding if zbar absent)
brew list zbar >/dev/null 2>&1 || brew install zbar || warn "zbar skipped (Swift fallback will be used)"
if [ ! -d /Applications/SwiftBar.app ]; then
  brew install --cask swiftbar && ok "SwiftBar installed"
else ok "SwiftBar"; fi
OPENVPN_BIN="$(command -v openvpn)"; ok "openvpn: $OPENVPN_BIN"

# ---------------------------------------------------------------------------
say "2/7  VPN details"
read -r -p "  Short name for this VPN (e.g. work) [myvpn]: " VPN_NAME
VPN_NAME="${VPN_NAME:-myvpn}"
read -r -p "  Your VPN username: " VPN_USERNAME
[ -n "$VPN_USERNAME" ] || die "username required"
read -r -p "  Path to your .ovpn profile: " SRC_PROFILE
SRC_PROFILE="${SRC_PROFILE/#\~/$HOME}"
[ -f "$SRC_PROFILE" ] || die "profile not found: $SRC_PROFILE"

mkdir -p "$RTDIR"
cp "$SRC_PROFILE" "$RTDIR/profile.ovpn"
VPN_PROFILE="$RTDIR/profile.ovpn"
ok "profile copied to $VPN_PROFILE"

# ---------------------------------------------------------------------------
say "3/7  Write config"
cat > "$RTDIR/config.sh" <<EOF
VPN_NAME="$VPN_NAME"
VPN_USERNAME="$VPN_USERNAME"
VPN_PROFILE="$VPN_PROFILE"
VPNCTL="$REPO/vpnctl.sh"
OPENVPN_BIN="$OPENVPN_BIN"
MGMT_HOST="127.0.0.1"
MGMT_PORT="7505"
OTP_MODE="append"
EOF
chmod 600 "$RTDIR/config.sh"
ok "config at $RTDIR/config.sh"

# ---------------------------------------------------------------------------
say "4/7  VPN password → Keychain"
if security find-generic-password -a "$VPN_USERNAME" -s "${VPN_NAME}-pass" >/dev/null 2>&1; then
  read -r -p "  password already stored — replace? [y/N]: " r
else r=y; fi
if [ "${r:-n}" = y ] || [ "${r:-n}" = Y ]; then
  read -r -s -p "  VPN password: " P1; echo
  read -r -s -p "  again:        " P2; echo
  [ "$P1" = "$P2" ] || die "passwords differ"
  security add-generic-password -U -a "$VPN_USERNAME" -s "${VPN_NAME}-pass" -w "$P1"
  unset P1 P2; ok "password stored"
else ok "kept existing password"; fi

# ---------------------------------------------------------------------------
say "5/7  TOTP seed → Keychain"
if security find-generic-password -a "$VPN_USERNAME" -s "${VPN_NAME}-totp" >/dev/null 2>&1; then
  read -r -p "  seed already stored — replace? [y/N]: " r
else r=y; fi
if [ "${r:-n}" = y ] || [ "${r:-n}" = Y ]; then
  echo "  Import the 2FA seed by:"
  echo "    1) QR image (screenshot of a single-account export QR)"
  echo "    2) typing the base32 secret key"
  read -r -p "  choice [1/2]: " c
  if [ "$c" = 1 ]; then
    read -r -p "  path to QR image: " QR; QR="${QR/#\~/$HOME}"
    OPENVPN_MENUBAR_HOME="$RTDIR" bash "$REPO/import-totp.sh" "$QR" || die "QR import failed"
  else
    read -r -s -p "  base32 secret: " S; echo
    security add-generic-password -U -a "$VPN_USERNAME" -s "${VPN_NAME}-totp" -w "$S"
    unset S; ok "seed stored"
  fi
  code="$(oathtool --totp -b "$(security find-generic-password -a "$VPN_USERNAME" -s "${VPN_NAME}-totp" -w)")"
  echo "  ${DIM}Current code: $code — must match your authenticator app now.${RST}"
else ok "kept existing seed"; fi

# ---------------------------------------------------------------------------
say "6/7  Lock profile + passwordless sudo (needs your login password)"
sudo chown root:wheel "$VPN_PROFILE"; sudo chmod 644 "$VPN_PROFILE"
AUTH="$RTDIR/.auth"; LOG="$RTDIR/vpn.log"
SUDOERS="/etc/sudoers.d/openvpn-menubar-$VPN_NAME"
sudo tee "$SUDOERS" >/dev/null <<EOF
$USER ALL=(root) NOPASSWD: $OPENVPN_BIN --config $VPN_PROFILE --auth-user-pass $AUTH --auth-nocache --management 127.0.0.1 7505 --daemon --log $LOG
$USER ALL=(root) NOPASSWD: /usr/bin/pkill -f "openvpn --config $VPN_PROFILE"
EOF
sudo chmod 440 "$SUDOERS"
sudo visudo -cf "$SUDOERS" >/dev/null && ok "sudoers pinned: $SUDOERS" || die "sudoers invalid (removed): $(sudo rm -f "$SUDOERS")"

# ---------------------------------------------------------------------------
say "7/7  SwiftBar plugin"
PLUGDIR="$(defaults read com.ameba.SwiftBar PluginDirectory 2>/dev/null || true)"
if [ -z "$PLUGDIR" ]; then
  PLUGDIR="$REPO/plugins"
  defaults write com.ameba.SwiftBar PluginDirectory "$PLUGDIR"
  ok "SwiftBar plugin dir set to $PLUGDIR"
else
  cp "$REPO/plugins/openvpn-menubar.10s.sh" "$PLUGDIR/"
  ok "plugin copied into existing SwiftBar dir: $PLUGDIR"
fi
chmod +x "$REPO/plugins/openvpn-menubar.10s.sh" "$PLUGDIR/openvpn-menubar.10s.sh" 2>/dev/null || true
open -a SwiftBar 2>/dev/null || true
sleep 1; open "swiftbar://refreshallplugins" 2>/dev/null || true

echo
ok "Done. Look for the lock icon in your menu bar → click → Connect."
echo "  ${DIM}CLI: $REPO/vpnctl.sh {connect|disconnect|status}${RST}"
