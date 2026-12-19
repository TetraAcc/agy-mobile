**English** | [日本語](README.ja.md) | [简体中文](README.zh-CN.md)

# AGY Remote (`agy_remote` · v2.9.12)

> **Cross-platform remote control hub for Google Antigravity**  
> Separated **Edge Gateway + Stateless Node Agents** backend with a **trilingual (EN / JA / ZH) Flutter workspace** across Windows Desktop, Android, and Web / iOS PWA.

[Interactive Showcase & Live Demo (docs/index.html)](docs/index.html)

---

## What's New in v2.9.12

- **Trilingual UI & Locale-Aware Typography**: Native English, Japanese, and Simplified Chinese localization with locale-matched font presets and optional Unified / Mixed font pairing.
- **Native LaTeX Math Rendering**: Block (`$$...$$`, `\[...\]`) and inline (`$...$`, `\(...\)`) formulas rendered via `flutter_math_fork`, with currency/code isolation and automatic text fallback.
- **5-Step Decision-Tree Setup Wizard**: Accessible from the Login screen before signing in, auto-shown once on first launch, and replayable from Settings — dynamically generating commands for Single-PC or Multi-PC deployments.
- **Native `/btw` Branches & 4D Diff Review**: Non-blocking side threads backed by native branches, plus turn-level diffs, inline review comments, remote PTY terminal, and Windows Transfer Capsule.

---

## Platform & Artifact Matrix

| Role | Platform | Status | Notes |
|---|---|---|---|
| **Host Node** | **Windows 10 / 11** | Supported | Includes GUI **Windows Tray Node App** (`IDE` or `CLI` engine). Install `agy` CLI as well if you need remote official account switching. |
| **Host Node** | **Linux** | Supported | No tray app — pair via Python CLI and run continuously as a `systemd` service (`IDE` or headless `CLI` engine). |
| **Host Node** | **macOS** | Not Supported Yet | macOS host nodes are not supported yet. Mac users can still control Windows/Linux nodes via the Web app. |
| **Client** | **Windows Desktop** | Supported | Native 3-pane workspace, system tray daemon, and edge **Transfer Capsule** for cross-node file/text drops. |
| **Client** | **Android** | Supported | Native APK with home-screen widgets, system `DownloadManager`, and foreground status service. |
| **Client** | **Web Browser** | Supported | Served directly by the Edge Gateway (`:8768`) with zero extra install. |
| **Client** | **iOS** | Web / PWA Only | No native iOS app yet — open your Gateway URL in Safari and tap **Share → Add to Home Screen**. |

---

## Zero-to-One Quick Start

### Prerequisites

1. **Antigravity ready on the target host**: Antigravity must be installed and signed in on the PC you want to control (keep the Desktop IDE open for `--engine ide`, or sign in to `agy` CLI for `--engine cli`).
2. **Python 3.11+** on the Gateway / Linux host.
3. **Private network or domain**:
   - **Virtual Mesh (Recommended)**: Use **Tailscale**, **ZeroTier** (supports self-hosted Moon relays), or **EasyTier** on your phone/client and host PCs to get private mesh IPs without opening public ports. (Pass `--ip <MESH_IP>` to `pair_cli` if your host has multiple LAN interfaces.)
   - **Custom Domain**: Configure your HTTPS reverse proxy pointing to Gateway `:8768`, then enter `https://<your-domain>` under **Configure Gateway URL** on the login screen.
   - **Firewall**: If your phone cannot reach the host, allow TCP ports `8768` (Gateway) and `8765` (Node Agent).

---

### Option A: Single PC (Control Just One Computer)

You do **not** need a second server. Run both the Gateway and the local Node Agent on the same PC:

```bash
cd server
pip install -e .

# 1. Initialize gateway_config.json and agent_config.json (defaults to 127.0.0.1; pass --host <Mesh-IP> or 0.0.0.0 for LAN/mesh, and --cookie-secure behind HTTPS)
python server.py init

# 2. Create your first admin user
python server.py user add --username admin --password "<YOUR_PASSWORD>" --role admin

# 3. Start the Edge Gateway (port 8768; add --host <Mesh-IP> or 0.0.0.0 for remote access)
python server.py gateway --port 8768
```

- **On Windows**: Launch the **Windows Tray Node App**, open `http://<Mesh-IP>:8768` (or the Desktop client), sign in, and click one-click local pairing in **Settings → Nodes & Power**.
- **On Linux**: Also start the Node Agent (recommended via `systemd --user`):
  ```bash
  python server.py agent --platform linux --engine cli
  ```

---

### Option B: Multi-PC Gateway (Manage Multiple Hosts)

1. Run the **Edge Gateway** on one always-on host (e.g. a Linux box or home server) using the commands in Option A.
2. Sign in to the Gateway from the app, then open **Settings → Nodes & Power** and generate a **6-digit pairing code**.
3. Connect each target PC:
   - **Windows target**: Launch **Windows Tray Node App**, enter your Gateway URL and the 6-digit code in the tray pairing dialog.
   - **Linux target**: Run the CLI pairing tool, then start the agent:
     ```bash
     python -m agy_hub.agent.pair_cli --gateway http://<GATEWAY_IP>:8768 --code <6_DIGIT_CODE>
     python server.py agent --config ~/.config/tetrasync/agent_config.json --platform linux --engine cli
     ```

---

## Security Architecture

- **Password & Session Auth**: Per-user random-salt `scrypt` password hashing (`hmac.compare_digest`), login rate limiting, custom two-part HMAC-SHA256 signed short-lived access tokens, and revocable refresh tokens (`HttpOnly; SameSite=Lax` rotating cookies on Web, set `cookie_secure: true` behind HTTPS; `FlutterSecureStorage` on native).
- **Zero-Trust Node Proxy**: Node Agents hold no user credentials and verify every proxied request with **HMAC-SHA256** and a **60-second** anti-replay timestamp window.
- **Scoped File Access**: Downloads and media streams use **600-second** single-file signed tickets; all workspace file operations are enforced by `RootRegistry` sandboxing with sensitive-file blacklists.
