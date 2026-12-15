# AGY Remote Hub (`agy_remote` · v2.9.0)

> **Google Antigravity 跨平台多节点远程协同控制中心**  
> 分离式 **Edge Gateway + 无状态 Node Agent** 后端架构与 **Flutter 全平台（Windows 原生桌面端 + 托盘一体化守护 / Web 工作台 / iOS PWA / Android 原生 + 桌面小组件）** 客户端，支持多用户长期共存、细粒度节点权限隔离、6 位一次性配对码接入、跨节点悬浮传送门直传文件与文字、Windows/Linux × IDE/CLI 引擎解耦、实时按需事件订阅、四维 Diff 审查、跨会话历史正文检索、受控文件沙箱、原生 Automations 调度与多渠道状态推送。

---

## v2.6.0 亮点：Android 桌面小组件、Prompt 定位条与全局历史搜索

在 `v2.6.0` 中，我们面向日常高频使用场景完成了多项客户端与多节点协作升级：
- **Android 原生桌面小组件全家桶（含平板横屏三列自适应）**：提供 `综合看板`、`极简时钟`、`紧凑双行时钟`、`今日日程`、`节点与配额` 5 款小组件；通过 Canvas 1:1 离屏渲染 6 款时钟字体与像素中文字体（`fusion_pixel_12px`），搭配分钟级 `AlarmManager` 精准走分、同步直推刷新转圈反馈与平板横屏三列布局；支持通过网关可选环境变量 `AGY_WIDGET_ICS_PATH` 接入标准 `.ics` 日程文件；
- **聊天区右侧 Prompt 快速定位条**：长对话（`>= 3` 轮）右侧自动浮现定位条，支持桌面悬停卡片预览点击与手机竖屏按住上下滑动（Scrubbing）松手跳转、左滑取消、超长轮次压缩窗口与脉冲高亮；
- **跨会话全局历史正文搜索与会话内「搜更早历史」**：节点支持全文扫描会话历史与已归档对话，侧边栏 300ms 防抖展示高亮正文摘要并点击直达目标 `step_index`；会话内支持一键检索未加载的更早分页历史；
- **待发附件取消即自动清理**：在待发附件栏点击「×」取消发送时自动安全删除节点端刚上传的临时文件；
- **斜杠技能菜单、Cron 倒计时与系统主题**：支持 `/` 技能菜单触发、自动化下次执行倒计时、跟随系统深浅主题与 Web 端 `version.json` 动态版本识别；
- **多节点运维与隔离通知**：支持管理员远程一键升级全部在线节点，并支持按节点配置 `notify_node_routes` 将通知路由至独立的 Discord / QQ / 外部命令目标。

---

## v2.4.x – v2.5.0 基础能力：三栏桌面工作台、旁路提问与多机运维地基

在 `v2.4.0` – `v2.5.0` 及最新服务端地基更新中，我们对前端工作台、交互体验与多节点引擎层进行了系统升级：
- **三层视觉色阶体系**：深色模式升级为 **Graphite Ink**（`#0D1014` 侧栏轨 / `#13171D` 主画布 / `#181D25` 浮层表面 / `#1E242E` 卡片），浅色模式升级为 **Crisp Gallery Stone**（`#F2F4F7` / `#FFFFFF` / `#F7F9FB`），Web 启动过渡页背景色与工作台无缝衔接；
- **全高三栏桌面工作台与三选项卡工作区**：宽屏（`>= 900px`）移除冗余全局 AppBar，左侧会话轨（`280px`）、中央对话流（`780px` 专注阅读列）与右侧工作区（`文件与预览` / `评审` / `顺便问` / `远程终端`）从顶部 `y = 0` 全高贯通，顶栏统一 `54px` 高度并随滚动浮现细分隔线；
- **执行过程折叠、「顺便问 (`/btw`)」与空白窗口多选上传**：回合内中间思考与工具调用自动聚合折叠（运行中实时展开）；支持不打断主对话的 `/btw` 上下文旁路提问与临时会话自动清理；支持在空白新对话草稿窗口直接贴图、拖拽、多选图片/文件并发上传；
- **Native 长驻登录态与平板自由浮窗**：Native 端采用 365 天免轮换长驻刷新与弱网容错恢复，适配 Android 平板自由浮窗 / 多窗口调度；
- **OS 与执行引擎解耦（Win/Linux × IDE/CLI）与热运维地基**：`AgentConfig` 与 `--engine auto|ide|cli` 将操作系统与后端引擎解耦，支持 Linux 桌面 IDE（`~/.config/Antigravity/app_storage.json` 与 `/proc/{pid}/exe` 探测）与 Windows CLI（原生 `agy.exe` 探测与进程树清理）；`/internal/health` 与网关 `NodeStatus` 暴露 `engine` / `os` / `engine_status`（含 CLI 鉴权状态感知）；网关支持公网 HTTPS 隧道 `5.0s` 自适应探测超时与管理员节点热管理接口（`PUT/DELETE /api/v2/admin/nodes/{node_id}`）；
- **中/日-英字体隔离与交付物过滤**：支持主语言（中/日）与次语言（`Inter` / `AgyMono`）独立配字并在连接节点后静默预加载；`Artifacts` 自动过滤临时构建与隐藏目录，仅展示真实用户交付物、类型徽章与摘要。

---

## 核心特性

### 1. 分离式网关与零信任节点架构
- **Edge Gateway**（FastAPI + SQLite WAL `hub.db`）：统一负责多用户鉴权、RBAC 节点隔离、静态前端托管（Web / PWA），以及 `/api/v2/nodes/{node_id}/*` 与 `/ws/v2/nodes/{node_id}/events` 的透明反向代理。
- **Node Agent**（无状态 FastAPI 服务）：仅在内网 / Tailscale 监听，不保存任何用户密码或会话凭证，所有请求强制验证网关 HMAC-SHA256 60 秒防重放签名头。
- **反代限流安全**：支持在本地反向代理（如 Cloudflare Tunnel `127.0.0.1`）后安全解析 `CF-Connecting-IP` / `X-Forwarded-For` 作为登录失败计数键，同时拒绝直连请求伪造转发头绕过限流。
- **多渠道精简状态通知（Discord + ntfy + 外部命令路由）**：网关原生支持 Discord Webhook、ntfy（含 `ntfy_token` 鉴权）及自定义外部通知命令（如 QQ 等外部渠道），支持按 `notify_node_routes` 为不同节点隔离路由接收目标，在任务完成、等待审批/`ask_question` 超时或异常中断时发送分级状态推送，绝不透传敏感对话正文。

### 2. 多用户认证、双通道会话与单文件签名 Ticket
- 密码采用每用户随机盐 **`scrypt`** 哈希 + `hmac.compare_digest` 恒定时间比对，内置登录失败限流锁定。
- 短时效 Access Token + 可撤销 / 轮换 Refresh Token（含复用检测并吊销全会话）：Web 端走同源 `HttpOnly; SameSite=Lax` Cookie，原生端使用 `FlutterSecureStorage` + `Authorization: Bearer`。
- 下载与流式外链走 **600 秒**（10 分钟）单节点单文件一次性签名 Ticket，彻底消除 URL 明文 Token。

### 3. Per-Connection 实时订阅、正向智能滚动与官方库只读边界
- **无损增量事件流**：`SessionEventHub` 按连接订阅的 `session_id` 优先增量追踪完整 `transcript_full.jsonl`（旧会话自动回退 `transcript.jsonl`），不长期持有文件句柄，支持断线自动重连与 `since_step` 补发，多设备并发互不串屏。
- **正向流式布局与智能阅读锚点**：聊天列表采用正向流式布局，发送新消息自动滚底，接收长 AI 回复或流式输出时保持停留在回复开头不抢夺视野，翻看历史时右下角浮现「有新消息 ↓」直达入口。
- **严格只读官方 DB 与原生会话同步**：对官方 `conversation_summaries.db` 全程使用 SQLite 只读 URI（`?mode=ro`）；支持原生重命名、与桌面端双向同步归档/召回及永久清理。
- **双平台真实控制与原生 Automations**：Windows 端通过异步 Connect-RPC 与 `language_server` 交互，Steam Deck 端托管 `agy` 子进程组（PGID）并支持可靠打断；内置原生 Automations 自动化管理面板与侧栏按项目/按活跃分组切换、运行呼吸灯。

### 4. 四维 Diff 体系、多格式预览与远程终端
- **四维变更审查**：对话流每轮内嵌 `本轮修改` 卡片、输入框上方常驻 `最新修改` 栏、消息内单步工具胶囊直达 `单步 #N`，以及 `ChangeReviewSheet` 四档切换（含 CJK 句词级对比、逐段批注组装与多仓库 Git Diff）。
- **多格式工作区预览**：支持代码高亮、受控文本轻编辑（`mtime` 409 并发冲突保护）、HTML/HTM 沙箱交互预览、`<agent-embed>` 内联卡片、Web PDF 同源内嵌预览以及纯标准库 `.docx` / `.xlsx` / `.pptx` 转 Markdown 只读预览。
- **内嵌远程终端**：桌面端右侧工作区与移动端独立终端页提供基于 `xterm` 的 WebSocket PTY 实时终端。
- **配套协同能力**：持久化每会话消息队列（`queue` / `immediate` 双模式）、弱网离线待发区自动补发、任务进度条与实时耗时计时、快捷指令抽屉、交互式 `ask_question` 直发卡片及会话产物浏览器（`/artifacts`）。

### 5. 受控文件沙箱与 Windows 映射驱动器兼容
- 所有目录浏览、文本读写、流式媒体与 Git 探针强制限定在 `RootRegistry`（`root_id` + 敏感黑名单 + `\x00` 二进制 415 嗅探），严禁访问凭据、数据库与签名密钥（`.env`、`.ssh`、`key.properties`、`*.jks` 等）。
- **映射网络驱动器原生兼容**：针对 Windows 下 RaiDrive 等 WebDAV/网络映射盘符（如 `Z:\`），在暴露给客户端的工作区根目录清单中保留原始盘符路径（`_client_paths`），同时在服务端内部安全映射到实际物理路径。

### 6. 全平台客户端打磨（Web 桌面 / Android 原生 / 平板 / iOS PWA）
- **Android 原生深度集成**：系统 `DownloadManager` 托管下载、工作区音视频免预缓存签名流直连系统播放器（`openRemoteMedia`）、前台运行常驻通知（`AgentStatusService`）、后台完成与提问震动提醒、接收系统分享内容与相机拍照直传。
- **iOS PWA 专属优化**：`180×180` 纯白底主屏幕高清图标、随系统明暗色切换的启动过渡屏、`viewport-fit=cover` 安全区适配及小屏防溢出保护。
- **排版与数学渲染**：内置 `LatexMathConverter` 将行内与块级 LaTeX 数学公式转译为标准 Unicode 符号；提供中文与英日（`Inter`、`BIZ UDP 黑体`、`日文明朝体` 等）多款自托管按需加载开源字体，以及 5 大分类响应式设置中心。

---

## 目录结构

```text
agy_remote/
├── .github/workflows/
│   ├── build-android.yml          # GitHub Actions 单架构 (arm64) 正式签名 APK 自动构建流水线
│   └── build-windows.yml          # GitHub Actions Windows 原生桌面端 + PyInstaller 托盘守护便携包构建
├── android/                       # Android 原生工程（Kotlin 桥接、5 款桌面小组件 & Canvas 字体渲染、前台通知、FileProvider）
├── windows/                       # Windows 原生工程（无边框一体化顶栏、Portal 边缘光环 LayeredWindow、桌面互斥锁）
├── ios/                           # iOS 工程与 AppIcon 图集
├── lib/
│   ├── core/
│   │   ├── config/                # ServerConfig、ComposerPrefs、WidgetPrefs、ResponsiveLayout、AppUpdateService
│   │   ├── network/               # ApiClient（Dio + 401 Refresh 拦截器 + Ticket）、TokenStore、双端适配器
│   │   ├── platform/              # PlatformBridge、AndroidNativeBridge、DesktopWindowService、WindowsUpdater
│   │   ├── realtime/              # NodeEventSocket（WS 订阅、心跳、指数退避重连）
│   │   ├── theme/                 # AppColors（三层色阶）、AppFonts（按需字体）、FontLoaderService 与 ThemeProvider
│   │   └── utils/                 # FileUtils、DurationUtils、LatexMathConverter（LaTeX 转 Unicode）
│   ├── features/
│   │   ├── auth/                  # AuthController & 登录页面
│   │   ├── automations/           # 原生 Automations 自动化管理面板
│   │   ├── chat/                  # MessageCard、PromptJumpRail、ChatScrollPolicy、MarkdownMessageBody、BottomInputBar、队列与步骤栏
│   │   ├── hub/                   # HubController、HomeScreen、PortalCapsuleView（跨节点传送门）、下载进度弹窗
│   │   ├── sessions/              # QuotaDrawer（品牌顶栏/分组切换/可展开多模型配额/项目树）、归档与新建会话弹窗
│   │   ├── settings/              # 响应式设置中心（含节点配对、文件接收目录与跨节点传输历史）
│   │   ├── terminal/              # xterm 远程 WebSocket PTY 终端
│   │   └── workspace/             # WorkspaceFilePicker、FileViewerSheet（HTML/PDF/Office）、ChangeReviewSheet、Artifacts
│   ├── models/                    # 强类型模型（对齐后端 Pydantic schemas）
│   └── main.dart                  # 应用入口（edgeToEdge 与主题注入）
├── server/
│   ├── agy_hub/
│   │   ├── __init__.py            # 统一后端版本号
│   │   ├── common/                # Schemas、scrypt/HMAC/Ticket、RootRegistry 沙箱、Office 预览、按轮次 Diff、Transcript 解析
│   │   ├── gateway/               # Edge Gateway App、hub.db、AuthService、NodeRegistry、小组件聚合 (widget.py)、Discord/ntfy 通知、流式反代
│   │   └── agent/                 # Node Agent App、HMAC 验签、SessionEventHub、PTY 终端、托盘守护 (win_tray.py)、配对 (pair_cli.py)、EngineProvider
│   ├── deploy/                    # systemd 单元模板与 Windows Task Scheduler 注册脚本
│   ├── tests/                     # pytest 单元与端到端测试套件
│   ├── gateway_config.example.json
│   ├── agent_config.example.json
│   ├── pyproject.toml
│   ├── tray_main.py               # Windows 托盘与守护进程入口
│   └── server.py                  # 统一 CLI 入口（gateway / agent / user）
├── test/                          # Flutter 单元与组件测试套件
├── web/                           # Web / iOS PWA 入口（apple-touch-icon、Graphite/Stone 自适应启动页、manifest.json）
├── pubspec.yaml                   # Flutter 工程配置
├── README.md
├── CHANGELOG.md
└── HANDOVER.md
```

---

## 快速上手

### 1. 后端初始化与账号创建

```powershell
cd server
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -e ".[dev]"

# 复制占位符配置并填入真实高熵密钥（>= 24 字符）、内网/Tailscale 节点地址及可选 Discord/ntfy 通知配置
copy gateway_config.example.json gateway_config.json
copy agent_config.example.json agent_config.json

# 创建管理员用户并授予节点权限
.\.venv\Scripts\python.exe server.py user add `
  --db hub.db `
  --username admin `
  --password "YourStrongPassword!123" `
  --role admin `
  --nodes deck windows `
  --default-node windows `
  --allow-delete
```

### 2. 启动后端服务

- **Windows 节点（Node Agent，默认自动/IDE 引擎，亦可通过 `--engine cli` 切换 CLI）**：
  ```powershell
  .\server\.venv\Scripts\python.exe server\server.py agent --platform windows --engine auto --config agent_config.json --host 0.0.0.0 --port 8765
  ```
  后台自启托管请使用 [install_windows_task.ps1](server/deploy/install_windows_task.ps1) 注册计划任务（默认仅监听 `127.0.0.1`；如需供 Tailscale 远端网关访问，调用时显式传入 `-BindHost <Tailscale_IP>`）。

- **Steam Deck / Linux 节点（支持 `--engine cli` 无头 CLI 或 `--engine ide` 桌面版 IDE，加 Edge Gateway）**：
  ```bash
  .venv/bin/python -u server.py agent --platform linux --engine auto --config agent_config.json --host 127.0.0.1 --port 8769
  .venv/bin/python -u server.py gateway --config gateway_config.json --host 0.0.0.0 --port 8768
  ```
  生产环境请参考 [agy-agent-deck.service](server/deploy/agy-agent-deck.service) 与 [agy-gateway.service](server/deploy/agy-gateway.service)。

### 3. 前端编译与测试验证

```powershell
# 获取依赖并静态分析
flutter pub get
flutter analyze --no-fatal-infos

# 运行 Flutter 全量测试与后端 pytest
flutter test
.\server\.venv\Scripts\python.exe -m pytest server\tests -q

# 构建 Web / PWA 生产产物（Gateway 自动优先挂载 ../build/web）
flutter build web --release --dart-define=APP_VERSION=v2.6.0+5042
```

### 4. Android APK 云端构建与桌面小组件配置

- 工作流位置：[build-android.yml](.github/workflows/build-android.yml)，支持在 GitHub Actions 页面一键触发（`workflow_dispatch`）或推送 `v*` 标签自动发布 Release，仅编译现代设备适用的单一 **`android-arm64`** 正式 APK（输出 `agy-remote-v2.6.0-bXXXX.apk` 与 `SHA256SUMS.txt`），构建号按 `5000 + GITHUB_RUN_NUMBER` 自动递增以确保可无损覆盖升级。
- **可选小组件 `.ics` 日历源**：在 Gateway 运行环境中设置环境变量 `AGY_WIDGET_ICS_PATH=/path/to/calendar.ics` 即可在桌面小组件展示近期日程与月历打点（未配置时自动降级为空日程）。
- **字体许可声明**：Android 桌面小组件内置的 `DotGothic16`、`Fusion Pixel 12px`、`Outfit`、`Barlow Condensed`、`DM Serif Display`、`Space Grotesk` 与 `Quicksand` 均采用 SIL Open Font License (OFL) 开源协议分发。
- 仓库 `Settings -> Secrets and variables -> Actions` 可选配置：
  - `ANDROID_KEYSTORE_BASE64`：`.jks` / `.keystore` 文件的 Base64 编码字符串
  - `ANDROID_KEYSTORE_PASSWORD`：Keystore 密码
  - `ANDROID_KEY_ALIAS`：密钥别名
  - `ANDROID_KEY_PASSWORD`：密钥密码
  - `DEFAULT_GATEWAY_URL`：可选，预设原生端默认网关 URL（通过 `--dart-define=DEFAULT_GATEWAY_URL=...` 编译注入）
