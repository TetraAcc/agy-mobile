[English](README.md) | [日本語](README.ja.md) | **简体中文**

# AGY Remote (`agy_remote` · v2.9.12)

> **Google Antigravity 跨平台多节点远程协同控制中心**  
> 分离式 **Edge Gateway + 无状态 Node Agent** 后端架构，搭配 **中 / 英 / 日三语 Flutter 客户端**（Windows 原生桌面端、Android 原生与 Web / iOS PWA）。

[交互式展示页与在线演示 (docs/index.html)](docs/index.html)

---

## v2.9.12 核心更新

- **全量三语界面与按语言适配字体**：原生支持简体中文、日本語、English，自动匹配当前语言字体并提供「全局统一 / 组合混排」切换。
- **原生 LaTeX 数学公式渲染**：接入 `flutter_math_fork` 渲染块级（`$$...$$`、`\[...\]`）与行内（`$...$`、`\(...\)`）公式，自动隔离货币数字与代码块并在异常语法时安全降级。
- **5 步决策树新人引导向导**：登录前即可打开、首次进入自动弹出、设置页可随时重开；按「单机 / 多机」「Windows / Linux」「IDE / CLI」与管理员账密动态生成接入命令。
- **原生 `/btw` 分支与四维 Diff 审查**：支持不打断主对话的旁路分支提问、带行内批注的变更评审、远程 PTY 终端与 Windows 边缘传送门。

---

## 平台与产物支持矩阵

| 角色 | 平台 | 支持状态 | 说明 |
|---|---|---|---|
| **宿主机节点** | **Windows 10 / 11** | 已支持 | 提供图形化 **Windows 托盘节点 App**（`IDE` / `CLI` 引擎）。若需远程切换官方账号，还需安装 `agy` CLI。 |
| **宿主机节点** | **Linux** | 已支持 | 无独立托盘 App，通过 Python CLI 配对并以 `systemd` 后台服务运行（`IDE` 或无桌面 `CLI` 引擎）。 |
| **宿主机节点** | **macOS** | 暂不支持 | 暂不支持控制 macOS 宿主机；Mac 用户仍可通过浏览器 Web 版远程控制 Windows / Linux 节点。 |
| **客户端** | **Windows 桌面端** | 已支持 | 三栏工作台、系统托盘常驻守护，以及跨节点拖放文件/文字的「传送门小胶囊」。 |
| **客户端** | **Android** | 已支持 | 原生 APK，支持桌面时钟/看板小组件、系统 `DownloadManager` 与前台状态常驻通知。 |
| **客户端** | **Web 浏览器** | 已支持 | 由 Edge Gateway（`:8768`）直接托管静态资源，打开浏览器即可使用。 |
| **客户端** | **iOS** | 仅 Web / PWA | 暂不支持 iOS 原生安装包，请用 Safari 打开网关地址并点击 **「添加到主屏幕」**。 |

---

## 从 0 到 1 快速上手

### 前置条件

1. **目标电脑已就绪 Antigravity**：被控电脑需已安装并登录 Antigravity（`--engine ide` 需保持桌面 IDE 打开；`--engine cli` 需先完成 `agy` 登录）。
2. **Python 3.11+**（运行 Gateway / Linux 节点的主机）。
3. **内网或自有域名**：
   - **虚拟内网（推荐）**：使用 **Tailscale**、**ZeroTier**（支持自建 Moon 私有中继）或 **EasyTier** 组网，无需公网端口映射即可获得虚拟内网 IP（多网卡环境可在 `pair_cli` 中指定 `--ip <虚拟内网IP>`）。
   - **自有域名**：配置 HTTPS 反向代理指向 Gateway `:8768`，在登录页展开 **「配置网关地址」** 填入 `https://<你的域名>`。
   - **防火墙**：若手机端连接超时，请检查放行 TCP `8768`（Gateway）与 `8765`（Node Agent）端口。

---

### 方案 A：单机使用（只控制一台电脑，无需额外服务器）

同一台电脑同时运行 Gateway 与节点即可：

```bash
cd server
pip install -e .

# 1. 生成初始配置文件（默认监听 127.0.0.1:8768；如需局域网/虚拟内网直连请传 --host <虚拟内网IP> 或 0.0.0.0；HTTPS 反代请加 --cookie-secure）
python server.py init

# 2. 创建首个管理员账号
python server.py user add --username admin --password "<YOUR_PASSWORD>" --role admin

# 3. 启动 Edge Gateway（默认仅本机回环；跨设备访问请加 --host <虚拟内网IP> 或 0.0.0.0）
python server.py gateway --port 8768
```

- **Windows**：启动 **Windows 托盘节点 App**，访问 `http://<虚拟内网 IP>:8768`（或使用桌面客户端）登录后，在 **「设置 → 节点与电源」** 一键注册本机节点。
- **Linux**：在同一台机器另开终端（建议配置 `systemd --user`）启动节点端：
  ```bash
  python server.py agent --platform linux --engine cli
  ```

---

### 方案 B：多机协同（一台常驻网关 + 多台被控节点）

1. 在一台常开设备（如 Linux 主机）按方案 A 启动 **Edge Gateway**。
2. 用客户端登录总网关，进入 **「设置 → 节点与电源」** 生成 **6 位一次性配对码**。
3. 接入其他需要控制的电脑：
   - **Windows 电脑**：运行 **Windows 托盘节点 App**，在托盘配对弹窗填入网关地址与 6 位配对码即可上线。
   - **Linux 电脑**：在终端执行配对并启动节点服务：
     ```bash
     python -m agy_hub.agent.pair_cli --gateway http://<GATEWAY_IP>:8768 --code <6位配对码>
     python server.py agent --config ~/.config/tetrasync/agent_config.json --platform linux --engine cli
     ```

---

## 安全机制概览

- **账号与会话鉴权**：每用户独立随机盐 `scrypt` 密码哈希 + `hmac.compare_digest` 恒定时间比对、登录失败限流、自定义双段 HMAC-SHA256 签名短期 Access Token 与可撤销 Refresh Token（Web 端走 `HttpOnly; SameSite=Lax` Cookie 并支持轮换，HTTPS 部署应开启 `cookie_secure: true`；原生端通过 `FlutterSecureStorage` 存储长期 Refresh Token）。
- **零信任节点代理**：Node Agent 不保存任何用户凭据，所有转发请求均强制校验 **HMAC-SHA256** 签名与 **60 秒**防重放时间窗。
- **受控文件沙箱**：下载与流式媒体采用 **600 秒**单文件一次性签名 Ticket，所有工作区读写受 `RootRegistry` 白名单与敏感文件黑名单严格隔离。
