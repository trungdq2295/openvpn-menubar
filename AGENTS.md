# AGENTS.md — setup playbook for AI coding agents

> **You are an AI agent (Claude Code, Cursor, etc.) helping a user set up `openvpn-menubar` on their Mac.** Follow this playbook top to bottom. It replaces a blind installer: you adapt to what you find, ask the user only for what you can't detect, and verify the result. Human users: you can also just run `bash install.sh` — see README.

## What you're building for the user

A macOS menu bar icon (via SwiftBar) that connects/disconnects an OpenVPN profile with **automatic password + TOTP 2FA**. Secrets go in the macOS Keychain; the OTP is generated on the fly with `oathtool`. One `sudoers` rule lets the exact `openvpn` command run without a password prompt.

## Golden rules (read before doing anything)

1. **Never print or echo secrets.** Not the VPN password, not the TOTP seed. Read them via hidden input or Keychain-to-Keychain, and confirm success by *status*, not by displaying values. If a tool would print a secret, redirect it to a file/Keychain or `/dev/null`.
2. **Never commit secrets.** `*.ovpn`, `config.sh`, `.auth`, `*.log` are git-ignored. Keep it that way.
3. **You cannot type the user's passwords.** For `sudo` and for the VPN password / seed entry, either run the step so the *user's terminal* prompts them, or give them the exact one-line command to run. Do not attempt to supply these yourself.
4. **Confirm before outward/irreversible actions** (pushing to a public repo, deleting things).
5. macOS only for now. If `uname` != Darwin, stop and tell the user.

## Step 0 — Detect the environment

Run and report what you find:
- `uname` (must be `Darwin`)
- `command -v brew` (required; if missing, point user to https://brew.sh)
- `command -v openvpn oathtool zbarimg swift` (note which exist)
- `ls -d /Applications/SwiftBar.app` (installed?)
- Look for existing OpenVPN profiles the user may already have:
  `find "$HOME" "$HOME/Library/Application Support" -iname '*.ovpn' 2>/dev/null | head`

## Step 1 — Install dependencies

Install only what's missing:
```bash
brew install openvpn oath-toolkit zbar
brew install --cask swiftbar   # only if /Applications/SwiftBar.app absent
```
Record the openvpn path: `OPENVPN_BIN="$(command -v openvpn)"` (usually `/opt/homebrew/sbin/openvpn`).

## Step 2 — Gather VPN details from the user

Ask (or infer from a found `.ovpn`):
- **Short name** for this VPN (namespaces Keychain items), e.g. `work`.
- **Username** (the VPN login). Hint: OpenVPN Access Server profiles often contain `# OVPN_ACCESS_SERVER_USERNAME=...`.
- **Profile path** (`.ovpn`). Inspect its non-secret directives to sanity-check — but **do not print** `<ca>/<cert>/<key>/<tls-crypt*>` blocks:
  ```bash
  grep -iE 'remote |auth-user-pass|static-challenge|cipher|dev ' "$PROFILE"
  ```
  If you see `static-challenge`, warn the user: this tool currently only supports OTP **appended** to the password field, not a separate challenge prompt.

Create the runtime dir and copy the profile in:
```bash
RTDIR="$HOME/.config/openvpn-menubar"; mkdir -p "$RTDIR"
cp "$PROFILE" "$RTDIR/profile.ovpn"
```

## Step 3 — Write the config

Write `$RTDIR/config.sh` (chmod 600) from `config.example.sh`, filling in real values:
`VPN_NAME`, `VPN_USERNAME`, `VPN_PROFILE="$RTDIR/profile.ovpn"`, `VPNCTL="<repo>/vpnctl.sh"`, `OPENVPN_BIN`.

## Step 4 — Store the VPN password (user types it)

Have the user run this in their terminal (hidden input, twice):
```bash
security add-generic-password -U -a "<USERNAME>" -s "<VPN_NAME>-pass" -w
```
Do not try to type it for them.

## Step 5 — Store the TOTP seed (never printed)

The user needs the **seed** (base32 setup key), not a 6-digit code. Two paths:

- **From a QR image** (single-account export — NOT the multi-account transfer QR):
  ```bash
  OPENVPN_MENUBAR_HOME="$RTDIR" bash ./import-totp.sh /path/to/qr.png
  ```
  `import-totp.sh` tries `zbar`, then falls back to a CoreImage Swift decoder (`qrimport.swift`) which is far more reliable on small/tight screenshots. The seed is stored straight into the Keychain and never printed.
  - If a user pastes a QR into the chat, it is cached on disk — pass that cached image path to the script.
- **From the raw key** (user types it): 
  ```bash
  security add-generic-password -U -a "<USERNAME>" -s "<VPN_NAME>-totp" -w
  ```

**Verify the seed** — print only the ephemeral 6-digit code (not the seed) and ask the user to confirm it matches their authenticator right now:
```bash
oathtool --totp -b "$(security find-generic-password -a "<USERNAME>" -s "<VPN_NAME>-totp" -w)"
```
If it doesn't match, the wrong account/QR was imported — redo this step.

## Step 6 — Lock profile + pinned passwordless sudo (user's password)

`openvpn` needs root for the tunnel. Pin NOPASSWD to the *exact* command only, and root-own the profile so it can't be edited to smuggle root scripts. Give the user this block to run (it prompts for their login password):
```bash
sudo chown root:wheel "$RTDIR/profile.ovpn" && sudo chmod 644 "$RTDIR/profile.ovpn"
sudo tee "/etc/sudoers.d/openvpn-menubar-<VPN_NAME>" >/dev/null <<EOF
$USER ALL=(root) NOPASSWD: <OPENVPN_BIN> --config $RTDIR/profile.ovpn --auth-user-pass $RTDIR/.auth --auth-nocache --management 127.0.0.1 7505 --daemon --log $RTDIR/vpn.log
$USER ALL=(root) NOPASSWD: /usr/bin/pkill -f "openvpn --config $RTDIR/profile.ovpn"
EOF
sudo chmod 440 "/etc/sudoers.d/openvpn-menubar-<VPN_NAME>"
sudo visudo -cf "/etc/sudoers.d/openvpn-menubar-<VPN_NAME>"   # must print: parsed OK
```
The command string in the sudoers file **must exactly match** what `vpnctl.sh` runs (same binary path, same args, same order) or sudo will still prompt. If you change `vpnctl.sh`, update this rule.

## Step 7 — Wire up the menu bar

```bash
PLUGDIR="$(defaults read com.ameba.SwiftBar PluginDirectory 2>/dev/null || true)"
# if empty: point SwiftBar at the repo's plugins/ dir
defaults write com.ameba.SwiftBar PluginDirectory "<repo>/plugins"
# if already set: copy plugins/openvpn-menubar.10s.sh into $PLUGDIR
open -a SwiftBar; sleep 1; open "swiftbar://refreshallplugins"
```

## Step 8 — Verify end-to-end (do not skip)

```bash
OPENVPN_MENUBAR_HOME="$RTDIR" <repo>/vpnctl.sh status        # OFF
OPENVPN_MENUBAR_HOME="$RTDIR" <repo>/vpnctl.sh connect
# poll status until CONNECTED (or read $RTDIR/vpn.log on failure)
OPENVPN_MENUBAR_HOME="$RTDIR" <repo>/vpnctl.sh status        # CONNECTED
```
Confirm the menu bar icon turns green. If connect fails, read `$RTDIR/vpn.log` — common causes: wrong password/OTP (AUTH_FAILED), sudoers mismatch (sudo prompts / permission denied), clock skew (TOTP off).

## Troubleshooting quick map

| Symptom | Likely cause | Fix |
|---|---|---|
| Menu asks for sudo password | sudoers command doesn't match `vpnctl.sh` exactly | regenerate Step 6 to match current args |
| `AUTH_FAILED` in log | wrong password or OTP, or server wants a separate challenge | re-do Steps 4–5; check `static-challenge` in profile |
| `AUTH_FAILED` after it worked before | password expired (rotates ~every 6 months) | menu → **Update password…**, or `vpnctl.sh setpass` — see "Rotating the password" below |
| Status always `OFF` after connect | openvpn died at launch | read `vpn.log`; check profile validity |
| TOTP code doesn't match app | wrong account imported, or system clock skew | re-import seed; check date/time sync |
| Icon missing after reboot | SwiftBar not set to launch at login | enable in SwiftBar → Preferences |

## Rotating the password (expires ~every 6 months)

If connect worked before but now fails with `AUTH_FAILED`, the VPN password has
likely expired. Only the Keychain password value needs updating — sudoers, the
profile, and the TOTP seed are unchanged.

- **Menu bar:** the icon turns red ("Auth failed (password expired?)") and shows
  **Update password…**. There's also an always-available **Update password…** item
  at the bottom of the menu. It runs `vpnctl.sh setpass` in a Terminal so the user
  types the new password (hidden, twice) — the agent never handles it.
- **CLI:** `vpnctl.sh setpass` → `security add-generic-password -U -a <USER> -s <VPN_NAME>-pass -w`.

The plugin auto-detects expiry by grepping the last lines of `vpn.log` for
`AUTH_FAILED` while the tunnel is `OFF`.

## Reusing across machines

Everything user-specific lives in `$HOME/.config/openvpn-menubar/` and the Keychain. The repo has no machine state. On a new Mac: clone, then run this playbook (or `bash install.sh`).
