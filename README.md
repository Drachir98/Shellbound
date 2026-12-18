# Shellbound — Native iPadOS SSH + Persistent tmux Client

A sleek, dark Linux-terminal native iPadOS SSH client built in Swift for connecting to a remote Kali Linux machine over **LAN** or **Tailscale**, using **`tmux`** for persistent remote sessions and designed for an **attached hardware keyboard**.

## Key Features
- **Real SSH2 + Real Terminal Emulation:** Built on Apple's official `swift-nio-ssh`, `swift-nio-transport-services` (`Network.framework`), and `SwiftTerm` (VT100/xterm-256color/truecolor, `vim`, `htop`, `tmux`, SIGWINCH resizing, OSC 52 clipboard).
- **`tmux`-First Persistence:** Automatically runs `tmux new-session -A -s <session>` on connect. Closing a tab, disconnecting, or backgrounding the app **never** kills your remote `tmux` sessions.
- **Honest iPadOS Lifecycle:** iPadOS suspends background TCP sockets after ~25–30 seconds. Shellbound uses a brief OS grace period on backgrounding and automatically reconnects & reattaches to your live `tmux` session on return.
- **Strict Security:**
  - Zero hardcoded credentials — passwords, private keys, and passphrases live exclusively in iPadOS Keychain.
  - Real SSH host key verification (TOFU SHA-256 fingerprint prompt + persisted `known_hosts` + strict red MITM block on host key mismatch).
  - Supports password auth, Ed25519 / ECDSA (P-256/P-384/P-521) OpenSSH keys (including bcrypt passphrase-encrypted keys), and in-app Ed25519 keypair generation.
- **Multi-Tab Hardware Keyboard Workspace:** Multiple simultaneous SSH/tmux tabs, `Cmd+T`, `Cmd+W`, `Cmd+K` (live remote tmux session switcher), `Cmd+R`, `Cmd+1..9`, `Option-as-Meta`, and custom key rebindings in Settings.

---

## Building Without a Mac (GitHub Actions)

1. Create a GitHub repository (public or private) and push this folder to `main`.
2. Open the **Actions** tab on GitHub.
3. Click **Build Shellbound iPadOS IPA** (it starts automatically on push, or click **Run workflow**).
4. Once green, scroll to **Artifacts** at the bottom of the workflow run and download **`Shellbound-iPadOS-IPA`**.
5. Unzip it to get **`Shellbound-unsigned.ipa`**.

---

## Installing on Your iPad (iPadOS 27.x) From Windows

Apple requires every app installed on an iPad to be code-signed. Because `Shellbound-unsigned.ipa` is unsigned, you sign and install it with your free Apple ID using a sideloading tool:

### Option A: Sideloadly (Fastest from Windows)
1. Install **iTunes** (non-Microsoft Store version) and **iCloud** (non-Microsoft Store version) on Windows, plus **Sideloadly** (`https://sideloadly.io`).
2. Connect your iPad via USB and tap **Trust This Computer** on the iPad.
3. Open **Sideloadly**, drag `Shellbound-unsigned.ipa` into the IPA box, enter your Apple ID, and click **Start**.
4. On the iPad: go to **Settings → General → VPN & Device Management**, tap your Apple ID profile, and tap **Trust**.
5. Enable **Developer Mode** if prompted (**Settings → Privacy & Security → Developer Mode** → restart iPad).
6. *(Free Apple IDs expire signatures after 7 days; re-sign with Sideloadly or use SideStore below for wireless on-iPad refresh.)*

### Option B: SideStore (Best Long-Term — Refreshes Directly on iPad)
1. Install **SideStore** on your iPad once using Windows (`https://sidestore.io`).
2. Transfer `Shellbound-unsigned.ipa` to your iPad's **Files** app (AirDrop, iCloud Drive, or USB).
3. Open **SideStore → My Apps → `+`** and select `Shellbound-unsigned.ipa`.
4. SideStore signs and installs Shellbound onto your iPad and can refresh it over Wi-Fi without plugging back into Windows.

### Option C: Mac + Xcode (If You Later Have a Mac)
```bash
brew install xcodegen
xcodegen generate
open Shellbound.xcodeproj
```
Select your iPad, choose your Team under **Signing & Capabilities**, and press **Run (`Cmd+R`)**.

---

## Preparing Your Kali Linux Machine

1. **Install and enable SSH + `tmux`:**
   ```bash
   sudo apt update && sudo apt install -y openssh-server tmux
   sudo systemctl enable --now ssh
   ```
2. **Optional — Install Tailscale (for connecting anywhere outside your home LAN):**
   ```bash
   curl -fsSL https://tailscale.com/install.sh | sh
   sudo tailscale up
   tailscale ip -4
   ```
   Install the **Tailscale** app on your iPad and sign into the same tailnet.
3. **Verify your Kali SSH host key fingerprint** (to compare during Shellbound's first-connection TOFU prompt):
   ```bash
   ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
   ```
4. **Recommended — Use Ed25519 SSH Key Auth:**
   In Shellbound, open **Settings → SSH Private Keys → Generate New Ed25519 Keypair**, tap **Copy Kali Install Cmd**, and run it on Kali to add your iPad's public key to `~/.ssh/authorized_keys`.
