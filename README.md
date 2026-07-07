# openvpn-menubar

One-click OpenVPN connect from the macOS menu bar — with **automatic password + TOTP (2FA)**. No more typing your password and copying a 6-digit code from an authenticator app every time.

Click the lock icon → **Connect**. Done.

![status: green lock = connected, grey = off, orange = connecting]

## How it works

- Your VPN **password** and TOTP **seed** are stored in the **macOS Keychain** (encrypted, gated by your login) — never in any file or in this repo.
- On connect, a script pulls both from the Keychain, generates the current OTP with `oathtool` (same algorithm as Google Authenticator), appends it to the password, and hands it to the `openvpn` CLI.
- A [SwiftBar](https://github.com/swiftbar/SwiftBar) plugin draws the menu bar icon and calls the script.
- `openvpn` needs root for the tunnel; a **pinned** `sudoers` rule allows *only that exact command* passwordless — nothing else.

All per-machine data (profile, logs, transient auth file, config) lives in `~/.config/openvpn-menubar/`, outside the repo.

## Requirements

- macOS (Apple Silicon or Intel)
- [Homebrew](https://brew.sh)
- Your OpenVPN `.ovpn` profile
- Your 2FA **seed** — the base32 setup key, or a single-account QR export. (You cannot use just the 6-digit code; the seed is what generates codes.)

> **Getting the seed:** In your authenticator (browser extension or app), export the *single* VPN account as a QR / show the setup key. Do **not** use the multi-account "transfer/export" QR — that's an encrypted blob, not a single secret.

## Install

Two ways — pick one.

### A) AI-guided (recommended)

Clone the repo, open it with an AI coding agent (Claude Code, Cursor, …), and say:

> "Set up openvpn-menubar for me."

The agent reads [`AGENTS.md`](AGENTS.md) and walks you through it interactively — detecting what's installed, finding your `.ovpn`, importing your 2FA seed from a QR you paste, and verifying the connection. It asks you only for what it can't detect (and never handles your passwords itself — you type those).

```bash
git clone https://github.com/trungdq2295/openvpn-menubar.git ~/openvpn-menubar
cd ~/openvpn-menubar
# then, in your AI agent: "set up openvpn-menubar for me"
```

### B) Plain installer (no AI)

```bash
git clone https://github.com/trungdq2295/openvpn-menubar.git ~/openvpn-menubar
cd ~/openvpn-menubar
bash install.sh
```

The installer will:
1. Install `openvpn`, `oath-toolkit`, `zbar`, and SwiftBar via Homebrew.
2. Ask for a short VPN name, your username, and your `.ovpn` path.
3. Store your password and TOTP seed in the Keychain (hidden input; seed can come from a QR image and is never printed).
4. Root-lock the profile and write a pinned passwordless-sudo rule (asks for your login password once).
5. Wire up the SwiftBar plugin and launch it.

Then click the lock icon in the menu bar.

Only "OTP appended to the password field" is supported (the common OpenVPN Access Server setup). Separate static-challenge prompts aren't handled yet.

## CLI usage

```bash
~/openvpn-menubar/vpnctl.sh connect
~/openvpn-menubar/vpnctl.sh status       # OFF | CONNECTING | CONNECTED | ...
~/openvpn-menubar/vpnctl.sh disconnect
~/openvpn-menubar/vpnctl.sh setpass      # update the Keychain password (hidden input)
```

## Updating an expired password

VPN passwords often rotate (e.g. every 6 months). When yours changes, connect
fails with `AUTH_FAILED` and the menu bar icon turns red with
**"Auth failed (password expired?)"**. To fix:

- **From the menu bar:** click the icon → **Update password…**. A Terminal window
  opens and prompts for the new password (hidden, entered twice); then click **Connect**.
  An **Update password…** item is also always available at the bottom of the menu for
  proactive rotation.
- **From the CLI:** `~/openvpn-menubar/vpnctl.sh setpass`

Only the password value changes — no sudoers or profile changes are needed.

Re-import a changed seed:
```bash
OPENVPN_MENUBAR_HOME=~/.config/openvpn-menubar ./import-totp.sh /path/to/qr.png
```

## Security notes

- Secrets never leave the Keychain except momentarily: on connect, `password+OTP` is written to `~/.config/openvpn-menubar/.auth` (mode `0600`) for `openvpn` to read, then wiped ~8 s later.
- The `sudoers` rule is pinned to one exact command string. The profile is `chown root` so it can't be edited to smuggle root `up`/`down` scripts.
- The management socket is bound to `127.0.0.1` with no password (local disconnect control). Fine for a single-user machine.

## Uninstall

```bash
bash uninstall.sh
```

Removes the Keychain items, sudoers rule, and plugin. Leaves Homebrew packages and `~/.config/openvpn-menubar/` (delete manually if desired).

## What's NOT in this repo

`.gitignore` blocks `*.ovpn`, `config.sh`, `.auth`, and `*.log` — none of your secrets or machine state can be committed.

## Roadmap

- **macOS** — working (SwiftBar menu bar).
- **Linux** — planned (likely a tray app or a `systemd` + status-notifier approach). Not yet implemented.

## License

No license yet — treat as source-available. Ask the author before reuse.
