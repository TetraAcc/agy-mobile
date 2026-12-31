# Changelog

所有面向用户与运维的核心变更均按时间倒序记录在此文件中。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.0.0/)。

---

## [Unreleased]

---

## [3.1.0] - 2026-12-31

### Added
- **Slate / Warm 双视觉风格重构**：新增完整 `ThemeExtension` 表面/字体/圆角/语法高亮 token 体系。**石板（Slate）**强调工具感（冷蓝灰底、锐利小圆角、1px 细线边框、紧凑行距、等宽元信息）；**暖炭（Warm）**强调阅读感（暖纸/棕炭底、大圆角、衬线标题、宽松行距、陶土橙右对齐用户气泡）。强调色默认跟随风格，并完整保留用户手动覆盖。
- **Android 桌面小组件 Slate / Warm 改版**：新增 `TetraWidgetTheme` 与亮暗双色外壳资源，支持跟随主题配色并保持对比度达标。
- **首屏 CJK 子集与双源 CanvasKit 回退**：新增自托管 `NotoSansSC-UiSubset.ttf` 预加载消除首屏中文方框；Web 启动器支持 `gstatic` 主源 + 超时/失败自动切换自托管 CanvasKit（2.5s 响应头超时 / 6s 总超时 / 24h 本地偏好记忆）。
- **网关 Brotli 静态资源预压缩与缓存优化**：无外部依赖支持 `.br` sidecar 静态回源；带版本/哈希静态资源与自托管 CanvasKit 下发 `Cache-Control: public, max-age=31536000, immutable`，`index.html` / `version.json` 保持 `no-cache`。
- **可插拔扩展配置**：网关与节点代理支持 `extensions` 显式开关配置（默认 fail-closed 关闭）。

### Fixed
- **鉴权刷新跨标签单飞与防误踢**：引入 Refresh Token `family_id` 隔离、Web Locks 跨标签单飞与 20 分钟保活机制，解决连续强刷或多标签并发刷新触发 `Refresh token reuse detected` 误登出问题。
- **Web 工作台 22 项体验与可访问性修复**：
  - 全面修复 Slate/Warm × 亮/暗 × 强调色组合对比度至 WCAG AA（>= 4.5:1），补齐三语（中/英/日）硬编码文案与登录过期提示。
  - 修复回底胶囊遮挡宽表格/正文/Workspace 边缘、Workspace 标签轻微截断、窄屏抽屉搜索 tooltip 遮挡节点选择器、吸顶任务进度压住标题等问题。
  - 明确远程终端入口与标签节点标识，Workspace 默认打开 `Review` 且不再自动重连终端。
  - 修正自动化会话短标题生成、未登录启动重复 refresh 与加载态空记忆闪烁等问题。
  - 脱敏 `settingsDirectUrlHint` 示例局域网地址为占位符 `http://192.168.1.10:8768`，并将测试夹具中的个人 IP/域名/用户名/邮箱/路径统一替换为中性占位符；移除 `agent/updater.py` 对私有仓库的回退请求，所有默认更新仓库统一指向公开的 `TetraAcc/agy-mobile`。

### Compatibility Notes
- **对外品牌**：应用界面、网页标题、小组件文案与安装提示统一使用 **AGY Remote**。
- **保留的兼容标识（避免破坏升级、数据迁移与原生通道）**：
  - Android 包名 `com.tetra.agyremote.agy_remote` 与 MethodChannel `com.tetra.tetrasync/android_native`：保证现有 APK 原地覆盖安装与 Flutter/Kotlin 通道一致。
  - 本地存储与安全键名（`tetrasync_widget_prefs`、`tetrasync_widget_token_aes_key`、`tetrasync_widget_clock_font`、`tetrasync_widget_pinned_sessions`、`tetrasync_portal_auto_copy_text`、`tetrasync_auth_refresh_v1`、`tetrasync_widget_*` Intent extra）：保证老版本用户偏好、小组件凭据与锁名平滑升级不丢失。
  - Windows 桌面端与安装器标识（`tetrasync/desktop_window` 通道、`TETRASYNC_PORTAL_AURA` 窗口类、`Local\TetraSyncDesktopFrontendMutex` / `Local\TetraSyncAgentTrayMutex`、`TetraSync.exe` / `TetraSyncAgent.exe`、`TetraSync_TrayAgent` / `TetraSync_SelfUpdater` 计划任务、`%APPDATA%\TetraSync\`、`%LOCALAPPDATA%\TetraSync\updates`、`Downloads\TetraSync`、`windows/installer/tetrasync.iss` 及发布包命名 `tetrasync-*`）：保证现有 Windows 安装包覆盖升级、托盘自启、配置读取与原地热更新脚本兼容。
  - Linux/macOS 默认路径（`~/.config/tetrasync/agent_config.json`、`~/.cache/tetrasync/noop_bin`、`.tetrasync_portal_history.json`）及内置图标资源文件名（`assets/branding/tetrasync_icon_{dark,light}.png`）：保证既有部署配置与资源引用无断链。

---

## [3.0.1] - 2026-12-26

### Added
- **非焦点任务完成应用内横幅与设置开关**：查看其他会话时，同节点（6s 轻量轮询）及其他在线节点（12s）后台任务完成后在顶部弹出毛玻璃悬浮横幅，支持 **「查看」** 一键跳转（含跨节点切换）、上滑关闭、鼠标悬停暂停倒计时与多任务排队 `+N` 角标；分屏已打开的会话、冷启动基线、手动停止/删除的会话自动静音防打扰。在 **设置 → 连接与通知 → 应用内通知** 提供开关（全员可见、默认开启、本地持久化）及「预览」按钮（中/英/日三语）。

### Fixed
- **弱网环境防重发幂等**：端到端引入 `client_msg_id`（后端按 `(session_id, client_msg_id)` 加锁 10 分钟幂等缓存；前端离线暂存与自动补发复用同一 ID，编辑正文后轮换新 ID），并为旧版节点增加 `sentAfterMaxStep` 已确认消息去重兜底。
- **行内代码选区高亮可见**：将暗/亮主题行内代码底色从 100% 不透明改为半透明叠加（`AppColors.inlineCodeBg`），避免遮挡 Flutter 底层绘制的蓝色文本选区框。
- **新建对话按钮主题色一致**：修复切换到非默认主题色（如蓝色）时侧边栏「新建对话」按钮仍硬编码绿色的问题。

---

## [3.0.0] - 2026-12-22

> **稳定版里程碑（进入维护期）**：随着 Google 官方推出 Antigravity 移动端，本项目以 `v3.0.0` 作为稳定收官基线，进入以安全修复与兼容性维护为主的阶段，定位为自托管多节点网关、多用户 RBAC 权限管理、跨节点传送门、远程 PTY 终端与 Tailscale / FRP 自定义组网方案。

### Added & Changed（汇总 `v2.9.2` – `v3.0.0`）
- **多语言、排版与数学公式**：原生支持简中 / 日 / 英三语界面与按语言匹配字体（统一/混排切换），接入 `flutter_math_fork` 渲染块级与行内 LaTeX 公式。
- **交互与会话工作流**：Orchestrator 编排/执行双模型二级级联菜单与 Turbo 模式、原生 `/btw` 旁路分支持久化、会话多选批量归档（可撤销）/永久删除（二次确认）、回退节点原文与去重附件非破坏回填（配合后端回退上限消除 DB 截断竞态）、设置分类重组与节点远程重启/关机。
- **自托管账号治理**：新增节点重命名、用户自助修改账号名称与密码、管理员重置密码，以及仅首次新手引导可原子创建唯一初始管理员（后续 `403` 锁死）。
- **网关与客户端自更新**：新增网关自更新与闲时自动更新（`.github/workflows/build-gateway.yml`），全面加固为 SHA256 fail-closed 校验（`hmac.compare_digest`）、放开 `sandbox.py` 更新、`web_dist` 与 `agy_hub` 成对原子目录替换及异常回滚、分块流式下载；客户端下载安装包（Windows ZIP / APK）接入流式 SHA256 校验（`crypto: ^3.0.6`）。

### Fixed & Hardened
- **桌面端终端输入**：Windows / macOS / Linux 启用 `hardwareKeyboardOnly` 绕过 `xterm 4.0.0` 缺少 `viewId` 导致的物理键盘吞键问题，并拦截带残留字符的 `KeyUp` 事件防双发。
- **安全与 CI 门禁**：全量清理测试夹具与注释中的个人邮箱/本地用户名（含 `git-filter-repo` 历史清理）并新增 `pii-guard` CI 门禁；`build-gateway.yml` 与 `build-windows.yml` 前置测试门禁；底层限制外链打开仅放行 `http` / `https` / `mailto`；4 个工作流锁定 `flutter-version: "3.50.0"` 并升级撤回依赖 `jni 1.2.0` → `1.3.0`。
- **桌面兼容性与品牌隔离**：剥离开源版 UI/图标残留，完成 `AGY Remote` 品牌独立；新增 Inno Setup 安装包流水线与 VC++ 运行时 DLL 随包分发。

---

## [2.9.0] - 2026-12-15

### Added
- **Windows 原生桌面端与一体式托盘守护进程（`TetraSyncAgent` + `build-windows.yml`）**：
  - 支持 Windows 原生独立客户端与系统托盘合一托管，关闭主窗口可保留低占用后台 Agent 运行，内置托盘右键菜单与应用内静默便携版自更新；
  - 新增 `TitleBarStyle.hidden` 无边框浅色一体化顶栏、窗口拖拽与双击最大化，以及左侧节点菜单收口与视觉微动效优化。
- **跨节点悬浮传送门（Portal Capsule）：互传文件 / 文字、边缘自适应与传输日志**：
  - 支持独立悬浮窗与边缘停靠（左右贴边为竖向药丸、上下贴边为横向药丸、闲置缩隐为边缘柔和呼吸光条），支持将本地文件拖入即刻通过内网直传至目标节点，以及在传送门直接向对端发送短文本/剪贴板内容；
  - 接收文件（Emerald）或文字（Amber）时触发 Win32 `UpdateLayeredWindow` 边缘渐隐光环提醒与托盘气泡通知；
  - 支持多文件串行排队与独立异常隔离，网关 `/agent/files/receive-transfer` 流式转发（`600s` 超时）避免大文件卡死；
  - 默认接收目录设为 `Downloads\TetraSync`（支持设置页一键打开与自定义），并支持持久化最多 200 条跨节点收发历史与失败原因排查。
- **6 位一次性节点配对码与 CLI 注册**：
  - 网关新增 `/api/v2/admin/nodes/pair-code` 与 `/api/v2/pair/redeem`，配合 Node Agent `pair_cli.py` 简化新节点零手填接入。
- **官方级对话回退与重做、直连提速与终端修复**：
  - 在用户消息下方提供官方 `Revert & Edit` 回退入口与重做交互；优化 WebSocket 事件流首帧直连加速；
  - 修复 Windows `ConPTY` (`winpty/OpenConsole.exe` 打包) 退码与物理键盘输入/粘贴冲突，统一 Win32 单实例互斥锁桌面隔离；修复托盘守护 `cfg_path` 启动异常、桌面端外层拦截 `Ctrl+V` 导致文本框无法粘贴文本以及 Windows 无边框最大化遮挡系统任务栏的问题，同时加固剪贴板图片/文件回退读取。

---

## [2.6.7] - 2026-12-10

### Fixed
- **修复手机端底部终端浮层点击收起后动画被冻结、视觉残留在屏幕下方的问题**：
  - 将 `HomeScreen._buildMobileTerminalOverlay` 外层改为自驱动 `TweenAnimationBuilder`，将 `TickerMode(enabled: _mobileTerminalOpen)` 移至最内层仅包裹终端实例，避免收起瞬间外层下滑与淡出动画被 `TickerMode` 冻结，并在滑出动画完成后自动切入 `Offstage(offstage: true)` 彻底消除视觉遮挡（后台 PTY 会话继续保活）。

---

## [2.6.6] - 2026-12-09

### Fixed
- **修复手机端右侧快速定位条（`PromptJumpRail`）滑动预览后松手不定位的问题**：
  - 重写 `HomeScreen._scrollToMatchedMessage` 离线项定位算法：剔除折叠态 `0px` 中间过程步骤计算初始比例，并结合当前视口已挂载消息范围（`minMountedIdx..maxMountedIdx`）做跨屏二分逼近，消除长对话变高项与折叠步骤导致的重复错误偏移死循环；
  - 重构 `PromptJumpRail` 触控状态机：使用 `VerticalDrag` 锁定手势竞技场避免边缘 `PointerCancel` 丢失目标，拖动期间锁定可见圆点切片映射，并将左滑取消阈值从 `64px` 放宽至 `140px` 防止右手拇指弧线滑动误取消跳转；
  - 修复 `<400dp` 窄屏手机下 `MessageCard` 底部时间戳与操作按钮行的右侧溢出问题。

---

## [2.6.5] - 2026-12-09

### Fixed
- **修复应用内下载 APK 因临时签名过期返回 `HTTP 403` 的问题**：
  - 网关侧将 `/api/v2/app/latest/apk` 临时下载签名有效期从 15 分钟延长至 12 小时（`43200s`）；
  - 客户端 `AppReleaseInfo` 新增 `isApkUrlExpiredOrExpiring` 过期预检，进入设置页或点击「下载并安装」发现缓存链接过期（或下载返回 `403`）时自动静默刷新签名链接并重下，同时将底层 Dio 异常格式化为简洁中文提示。

---

## [2.6.4] - 2026-12-09

### Added
- **App 全域微交互动效、手势操作与动态胶囊拖拽抓手**：
  - **顶部灵动胶囊通知（`AppTopToast`）**：全站替换底部遮挡输入框的默认 `SnackBar`，支持毛玻璃描边、弹性滑入、上滑/点击立即收起及行内动作按钮（如归档一键撤销）；
  - **统一动态胶囊拖拽抓手（`ResizablePillHandle`）**：双窗格分屏线（含 50:50 居中磁吸）、宽屏右侧工作区（文件 / 评审 / 远程终端 / 顺便问）左边缘与手机端底部终端浮层顶边统一采用悬停/拖拽发光胶囊抓手，支持双击复位默认尺寸及手机端终端 `35%–93%` 无级高度调节；
  - **阻尼折叠与物理按压手感**：`TurnProcessFoldCard`、思考过程卡片、输入框动态停靠栏与回到底部悬浮胶囊全面补齐平滑阻尼过渡，右侧工作区抽屉采用保活宽度裁剪推拉（避免终端 PTY 列重排抖动），高频按钮配备 `TactileScale` 微按压回弹及发送/停止丝滑切换；
  - **侧边栏手势、全屏图片灯箱与界面精修**：移动端会话抽屉新增「右滑置顶 / 左滑归档（带撤销）」与后台运行脉冲呼吸环；对话图片升级为 `Hero` 全屏沉浸灯箱（支持双指缩放与单指下滑跟手关闭）；新增极简轮换欢迎语、会话加载骨架屏、手机顶栏节点状态快切、长代码块折叠、流光思考指示器、自动化面板 4 组常用模板一键预填及 PWA 开屏主题色同步。

### Changed
- **渲染缓存优化、主题前景对比度校准与个人助理精简**：
  - 为 `normalizeMarkdownMath` 与代码块 `highlight.parse` 语法树增加 LRU 缓存（搜索高亮叠加保留原语法着色），为 `HomeScreen` 消息派生结构增加引用记忆化与 `RepaintBoundary` 隔离；
  - 新增 `AppColors.accentForeground` 按主题色校准深色模式主按钮前景对比度，清理散落硬编码色值统一至冷蓝灰 Token；
  - 从个人助理面板与后端 `AssistantService` 移除无用的 Spotify 控制卡片及相关动作。

### Fixed
- **修复非 `admin` 写权限用户窗口尺寸变化时终端被误卸载的问题**：
  - 移除 `HomeScreen` 帧后布局迁移回调中残留的 `role == 'admin'` 判断，与 `canWrite` 终端权限保持一致。

---

## [2.6.3] - 2026-12-08

### Added
- **节点写权限解锁终端/切号/重启 IDE + 设置页用户管理 + 终端按需提权开关**：
  - 将远程终端、官方账号切换与桌面端 IDE 重启的访问权限从仅限 `admin` 调整为按节点写权限（`canWrite`）控制，普通用户（如 `member`）可操作名下授权节点而继续保持网关管理与小组件隐私隔离；
  - 设置页「节点控制」新增 **用户与权限管理**（仅 `admin` 可见），支持查看用户列表、新建用户、按节点调整「读 / 写 / 删 / 默认」权限及强制踢下线；
  - `install_windows_task.ps1` 新增可选 `-Elevated` 参数；Windows Node Agent 在管理员上下文运行时默认通过 `SaferCreateLevel(SAFER_LEVELID_NORMALUSER)` 降权启动标准用户 PowerShell（Medium Integrity），仅当 `admin` 在终端顶栏显式开启「🛡 管理员」开关（`?elevated=1`）时才切入管理员终端。

### Fixed
- **修复同标签页退出/切换账号后 `HubState` 残留旧节点 ID 的问题**：
  - `HubController` 监听 `authControllerProvider`，在从已登录态退出或切换用户时自动重置 `HubState`，避免换号瞬间向旧节点发起越权请求。

---

## [2.6.2] - 2026-12-08

### Added
- **Agent Platform (Google Cloud) 识别与 Token 用量统计展示**：
  - `WindowsEngineProvider` 通过 `GetUserStatus.userTier`（`agy-business-paygo-tier` / `Agent Platform` / `usesGcpTos`）自动识别 Agent Platform 登录态，`DeckEngineProvider` 通过 `agy usage` 的 `no quota summary is available` 识别无配额账号模式，在 `QuotaResponse` 中新增 `account_mode` 与 `token_usage`（`today` / `total`）；
  - **个人账户**在官方实时配额下方补充展示「今日 Token 用量」（输入、缓存读取、输出、思考输出与对话轮次，按会话/库增量缓存）；
  - **Agent Platform 账户**在折叠态直接展示 `今日 XXX · 累计 XXX tokens`，展开后展示「今日 Token 用量」与「累计总用量」双分组卡片。

### Fixed
- **修复 Steam Deck 切号后复用旧账号配额缓存的问题**：
  - `DeckEngineProvider.fetch_quota` 仅在缓存 `account_email` 与当前一致时才命中 300s 缓存，切号至无配额账号后不再误显示前账号的配额缓存。

---

## [2.6.1] - 2026-12-08

### Added
- **全自动无头官方账号切换（零本地浏览器弹窗 + 自动跳转授权 + 登录态防误判）**：
  - 节点 Agent 新增 `AccountOAuthManager`（`POST /agent/account/oauth/start` 与 `/complete` 及网关管理员代理路由）：在后台 `480×40` 宽终端 PTY 中自动执行官方 `agy` `/logout` 与登录选择，通过会话级本地浏览器拦截垫片（Linux `xdg-open`/`gio` 配合剥离 `DISPLAY`/`WAYLAND_DISPLAY` 但保留 `DBUS_SESSION_BUS_ADDRESS`，Windows 现编译 `rundll32_capture_v2.exe` 无 BOM 捕获 + 清除 `SSH_*`）安全抓取完整 OAuth URL 并保持宿主机零弹窗；
  - 前端 `RemoteOAuthDialog` 拉取授权链接后自动直达浏览器完成 Google 授权（带单次触发防重入保护），并将大超时（40s/45s）适配至网关长连接请求。

### Fixed
- **加固登录态确认与回环保护，防止切号未完成时误重启 IDE**：
  - `complete_switch` 提交授权码前先拦截提前失效的 OAuth 会话，且要求明确观测到官方 CLI 已登录信号（排除未登录欢迎语中的 `"welcome"` 等伪阳性）后才触发重启桌面端 IDE，否则明确返回失败提示并中止重启。
- **消除 Steam Deck 后台 `agy` 刷新配额时的浏览器标签风暴**：
  - `DeckEngineProvider.fetch_quota` 改用官方只读 `agy usage` 命令替代交互式 `agy -p /quota`，并统一在后台 CLI 环境剥离显示变量、注入无害 `xdg-open` 垫片；修复 POSIX PTY 创建丢失 `pty.openpty()` 的缺陷。
- **修复 Windows 远程重启桌面端 Antigravity IDE 的进程树等待与标准拉起**：
  - 等待旧 `Antigravity.exe` 进程树彻底退出后再通过 `explorer.exe` 拉起新实例，避免锁屏或窗口残留导致的启动失败。

---

## [2.6.0] - 2026-12-08

### Added
- **远程官方账号切换向导 & 一键远程重启桌面端 IDE（仅管理员写权限）**：
  - 侧边栏配额卡片新增「切换账号」与「重启 IDE」快捷入口；点击「切换账号」打开带顶部引导条的官方 `agy` CLI 交互终端，支持一键发送 `/logout`、提取并打开终端 OAuth 链接、转发手机浏览器 `http://localhost:...` 官方 OAuth 回调至本机 CLI（`POST /api/v2/nodes/{node_id}/account/oauth/relay`，严格回环高端口校验防 SSRF），完成后一键触发网关重启目标节点 `Antigravity.exe`（`POST /api/v2/nodes/{node_id}/engine/restart`）并自动刷新配额。
- **手机/平板端远程终端复制与链接提取**：
  - `TerminalPanel` 顶栏新增「复制 / 选文」按钮：已有选区直接复制，无选区弹出原生 `SelectableText` 终端输出视图（支持手机长按拖选、一键复制全部，并自动提取终端内的 `https://` 链接支持一键复制或浏览器直达）。
- **对话内代码块支持语法高亮下局部选择复制**：
  - `CodeBlockWidget` 将不可选的 `HighlightView` 替换为 `highlight.parse` + `SelectableText.rich`，完整保留语法高亮配色并支持手机长按拖选与桌面鼠标局部复制。

### Fixed
- **Windows 远程终端自动同步最新系统/用户 `PATH`**：
  - `terminal.py` 在 Windows 下启动 ConPTY 时自动合并读取注册表最新 `Machine + User` `PATH`（并自动纳入 `%LOCALAPPDATA%\agy\bin`），新装 CLI 工具无需重启 Node Agent 即可立即识别。

---

## [2.5.10] - 2026-12-08

### Added
- **平板/宽屏 App 内置原生双栏分屏（跨 Node / 跨 Session 独立并行）**：
  - 新增 `SplitWorkspaceHost` 与轻量协调器 `splitWorkspaceProvider`，在屏幕宽度 `≥ 980dp` 时支持一键开启双栏分屏，通过 Riverpod 嵌套 `ProviderScope` 与独立 `HubController(isSecondaryPane: true)` 并排运行两个完全对等的原生 `HomeScreen`；
  - 左右两栏各自按半屏宽度注入局部 `MediaQuery` 与 `ClipRect`，呈现 100% 统一的半屏原生设计语言，各自独立拥有原生抽屉、对话搜索、Artifacts、远程终端、评审、队列、回退与 WebSocket 实时流；
  - 同一节点时右栏抽屉自动隐藏「新建会话」，跨节点时保持全功能；开启分屏自动优先连接另一个在线节点（或避开左栏同一会话），支持中间拖拽分割线调比例（双击恢复 50:50）与零请求原地互换左右窗格（`⇄`）。

### Fixed
- **修复桌面小组件课程卡片在手机窄列下教室信息被裁掉的问题**：
  - 优化网关 `widget.py` 课程时间与教室徽章紧凑格式（单节显示 `今日 HH:MM` + `211教室`/`9807研究室`，连堂短教室保留完整区间），使现有桌面小组件无需截断即可完整展示教室信息。

---

## [2.5.9] - 2026-12-07

### Fixed
- **彻底修复 Android 桌面小组件在手机与平板上点击刷新无响应 / 看似静态的问题**：
  - 限制小组件离屏 Bitmap 渲染倍率（文本 `1.25f`、时钟 `1.65f`）并校准 `bmp.density` 保持 1:1 物理尺寸，移除 `renderText` 空白填充，大幅压缩 `RemoteViews` Binder 体积防止超过 1MB 静默丢弃更新；
  - 将 `notifyAllWidgets` 从异步广播改为同步直推 `AppWidgetManager.updateAppWidget`，消除广播延迟与 `onUpdate` 递归重入，并增加最短 `380ms` 转圈可见时长；
  - 扩大刷新按钮触控热区至 `34dp`（status 为 `32dp`）并同时绑定外层 `widget_refresh_box`，同步失败时在右上角明确提示原因（未登录/登录过期/网络不通/HTTP 状态码）。

### Changed
- **待发附件取消即清理服务端临时文件**：
  - 节点新增 `POST /agent/sessions/{sid}/uploads/remove`（含路径越界拦截与幂等删除），待发附件栏点击「×」取消时自动清理刚上传的临时文件（含上传中取消的竞态补删）。

---

## [2.5.8] - 2026-12-07

### Added
- **聊天区右侧 Prompt 快速定位条**：
  - 对话达 3 轮及以上时自动显示，支持桌面/平板悬停预览卡片与点击跳转，手机竖屏按住上下拖动（Scrubbing）松手跳转与左滑取消；超长对话自动窗口压缩映射，顶部集成「更早历史」加载短竖条，跳转后触发柔和脉冲高亮。
- **跨会话全局历史正文搜索与会话内更早历史检索**：
  - 节点 Agent 新增 `GET /agent/sessions/search`（支持 `include_archived` 与单会话 `session_id`），`messages` 接口新增 `include_step` 自动扩展加载历史区间；
  - 侧边栏搜索新增 300ms 防抖同步检索历史对话正文与高亮摘要片段，支持切换「含已归档」并点击直达目标消息；
  - 会话内搜索栏新增「搜更早历史」入口，突破默认 60 条分页截断限制。

---

## [2.5.7] - 2026-12-07

### Added
- **平板横屏三列宽屏桌面小组件自适应**：
  - 新增 `widget_dashboard_wide_pixel.xml` 与 `widget_dashboard_wide_modern.xml`，当小组件处于横屏宽容器（`width >= 500dp && width > height * 1.25`）时自动切换为三列布局，按三列各自实际宽度渲染时钟、紧凑月历、单行日程、节点状态与关注会话。

### Fixed
- **修复像素风桌面小组件在宽屏下被拉伸裁剪的问题**：
  - 移除 `widget_dashboard_pixel.xml` 中全部 `android:adjustViewBounds="true"`，并解除 `TetraWidgetRenderer` 原 `440dp` 宽度硬上限，避免 Bitmap 等比放大导致底部节点与会话被裁出可视区域。

---

## [2.5.6] - 2026-12-07

### Added
- **独立课表 + 教室 & WebClass 未交作业 DDL 融合（方案 A）**：
  - 网关新增 `timetable.json` 与 `webclass-assignments.json`（`未提出` 作业 DDL）聚合，桌面小组件右侧日程区置顶显示今日课程与教室（含周五连续实验合并与 `9807 研究室` / `211 教室` 标注），并保留 WebClass 蓝条 DDL 与月历蓝点干净隔离。
- **管理员全节点维护更新**：
  - 网关新增 `/api/v2/admin/nodes/{node_id}/update/{status,apply}`，设置页「节点控制」支持管理员直接查看并一键远程升级全部受控在线节点。
- **App 内新增「缝合像素」中文字体**（通过网关静态字体按需加载）。
- **Android 原生增强**：
  - 设置页「Android 桌面小组件」新增「后台保活 / 忽略电池优化」状态检测与一键跳转入口；
  - 4×7 看板节点芯片支持点击直达对应节点；
  - 桌面小组件刷新按钮（`↻`）与设置页节点刷新添加旋转转圈动效。

### Changed
- **全部 6 款桌面小组件时钟统一改走 Canvas 离屏渲染与分钟级刷新**：解决非像素模式其余 5 款字体在真我/ColorOS 桌面无法切换的问题，同时清理 12 个废弃的 `widget_*clock_slot_*.xml`。

---

## [2.5.5] - 2026-12-07

### Fixed
- **彻底修复 4×7 桌面小组件像素模式字号不统一与全像素时钟**：
  - 修复 `layout_weight="1"` + `adjustViewBounds="true"` 导致「当前账号节点」「关注会话」标题 Bitmap 被等比拉伸放大 2 倍的问题（新增 `fullWidth` 等宽画布渲染与 `1:1` 物理尺寸显示）；
  - 全量改用 Canvas 离屏渲染 6 款时钟字体（含 `DotGothic16` 像素时钟），搭配 `AlarmManager` 分钟级 `ACTION_CLOCK_TICK` 精准走分，真我/ColorOS 桌面不再回退为系统原生字体；
  - 专为 4×7 窄宽布局优化月历顶行间距（`2026/12` + `N日程`）、日程双行字号与会话行高，完整呈现 4~5 条关注会话。

---

## [2.5.4] - 2026-12-07

### Added
- **Android 桌面小组件方案二（原生时钟 + Canvas 缝合像素 12px 正文）**：
  - 新增 `TetraWidgetBitmapRenderer`，在点阵像素模式下保留原生实时 `TextClock`，将日期、月历、日程、节点状态与关注会话离屏绘制为高清缝合像素 12px Bitmap，绕过真我/ColorOS 等第三方桌面的自定义字体限制并随系统深浅色实时重绘；
  - 5 款小组件桌面默认名称精简为纯功能名（`聚合看板` / `极简时钟` / `叠层时钟` / `日程日历` / `节点状态`）。
- **设置页小组件字体芯片真实字形预览**：
  - Android 端通过 `getWidgetFontBytes` 原生桥接按需注册 6 款小组件字体，字体芯片直接以对应字体渲染本身（`点阵像素` 使用缝合像素，`15:48` 展示对应时钟字形）；
  - Web 端隐藏无意义的 Android 桌面小组件设置区块。
- **私有仓库应用内自动更新支持**：
  - 网关 `/api/v2/app/latest` 为私有库下发 15 分钟 HMAC 签名链接，新接口 `/api/v2/app/latest/apk` 验签后换取 GitHub Assets 临时预签名直链并 `302` 重定向，解决客户端内更新 404 问题。

### Changed
- **App 内置楷体升级为「仓耳今楷」**：替换原「霞鹜文楷」为 `TsangerJinKai02-W03.ttf`（保留 `wenkai` ID 平滑迁移）。
- **放大 5 款小组件字号**：Pixel 与 Modern 布局主文字统一拉大至 `14.5~15.5sp`、次级文字 `12.5~13.5sp`，对齐手机桌面 App 图标名称大小。
- **清理设置页「连接与通知」旧版残留**：移除遮罩 URL 展示、`Discord Webhook URL` 输入框及过时配置教程，仅保留通道开关与阈值配置。

### Fixed
- 修复断网或连不上网关时切换字体误报「字体文件暂不可用」的问题，新增 `FontLoadFailure` 精准提示网络与服务端原因。

---

## [2.5.3] - 2026-12-07

### Changed
- **主题模式支持“跟随系统”并设为默认**：
  - `ThemeController` 默认切换为 `ThemeMode.system`（新增 `app_theme_mode` 持久化键并向后兼容旧版 `is_dark_mode`）；
  - 设置页「主题模式」分段器升级为「跟随系统 / 日间 / 夜间」三选项，并实时展示当前系统明暗状态。
- **登录页翡翠绿强调色统一**：
  - 登录表单聚焦边框、主登录按钮底色/描边与加载指示器全面对齐当前主题强调色（适配日/夜双色）。
- **Android 桌面小组件字号与排版优化**：
  - 6 款开源时钟字体槽（`widget_clock_slot_*.xml`）字号由 `38sp` 放大至 `46sp`；
  - 整屏看板（Modern / Pixel）优化内外边距与日期、状态胶囊、日历及信息文字字号，提升手机桌面可读性。

---

## [2.5.0] - 2026-12-06

### Added
- **官方模型矢量图标与精简短名**：
  - 新增 `ModelBrandIcon` 矢量绘制组件，替换原有的 Emoji 图标，清晰呈现 Gemini 四色星标、Claude 星芒与 GPT 图标；
  - 底栏模型胶囊切换为精简短名（如 `Neon`、`Carbon`、`Opus 5.5`、`Pro 3.1`），不挤占手机端空间，列表内保留完整官方名称。
- **会话内执行模式与思考强度控制（含 Orchestrator）**：
  - 将「执行模式（自动 / 接受编辑 / 规划模式）」与「思考强度（默认 / 低 / 中 / 高 / 最高）」整合进模型选择面板顶部，不新增底栏按钮；
  - 后端 `IdeEngineProvider`（`thinkingLevel` / `conversationalPlannerMode`）与 `CliEngineProvider`（`--mode` / `--effort`）双端透传。
- **`@` 提及联想与 `/` 斜杠工作流菜单**：
  - 输入框输入 `@` 自动联想本轮变更文件、工作区文件与历史会话；
  - 输入框开头输入 `/` 自动弹出精选斜杠工作流（`/grill-me` 访谈对齐、`/learn`、`/plan`、`/goal`、`/review`），点击即展开。
- **IDE 原生 `/rewind` 对话回退**：
  - 接入 `GetRevertPreview` 与 `RevertToCascadeStep`，支持在消息操作栏点击「回退」预览受影响代码文件，并自由选择「仅回退对话（保留代码）」或「回退对话并撤回代码修改」。
- **节点能力面板与原生远程 OAuth 登录**：
  - 侧边栏新增「节点能力」入口，查看当前节点实时 MCP 状态/工具数（IDE 端支持开关与刷新重连）、已装插件及可搜索 Skills；
  - 新增统一远程 OAuth 授权流程（MCP 粘贴授权码模式 + Google Workspace 插件严格受限 `127.0.0.1/callback` 安全转发），并同步接入聊天 `<plugin-card>` 富显示卡片的「远程登录授权」按钮。
- **私有仓库自更新支持**：
  - `NodeSelfUpdater` 支持通过 `AGY_GITHUB_TOKEN` / `GITHUB_TOKEN` 环境变量注入临时 HTTP Basic 认证头拉取私有仓库更新，为仓库转 Private 后继续远程自更新铺路。

### Fixed
- 修复模型选择器内 Claude 配额不随抽屉刷新同步（`GetCascadeModelConfigData` 返回陈旧 100%）的问题，改为实时对齐抽屉真实配额（`GetUserStatus`）。
- Markdown 多列表格改用 `IntrinsicColumnWidth()` 与横向滚动条，修复手机端竖排挤压不可读的问题。
- 执行过程折叠卡片在运行中也默认折叠（保留点击展开与交互提问自动展开），避免过程步骤刷屏。
- 侧栏「按活跃」视图移除「已置顶」分组（置顶仅在「按项目」视图生效）；上下文圆环 `/compact` 入口限定仅 CLI 节点展示。

---

## [2.4.8] - 2026-12-06

### Added
- **上下文容量原生圆环与明细弹窗（IDE + CLI 双端）**：
  - `IdeEngineProvider` 通过 `GetCascadeTrajectoryGeneratorMetadata`（支持 `generatorMetadataOffset` 增量拉取与 2.5s 缓存）读取 `contextWindowMetadata` 与单轮 `usage`；`CliEngineProvider` 只读解析 `conversations/<sid>.db` 中的 `gen_metadata` protobuf 记录；
  - 前端在输入框发送按钮旁新增 20px 官方原生极简圆环（三档状态色、桌面端悬停提示），点击展开多段占比条、中文化分类明细（保留英文原名供后续英文模式复用）、上轮输入/缓存/输出统计及一键 `/compact` 入口。
- **成员节点版本与自更新权限**：
  - 放开普通成员在已授权可写且非网关本机（`is_local=False`）节点上查看版本状态与触发自更新的权限；网关宿主机节点（`is_local=True`）仍严格限定仅管理员可更新。
- **原生 IDE `/btw` 旁路提问与临时会话隐藏**：
  - IDE 端 `/btw` 切换为原生 `StartCascade(CORTEX_TRAJECTORY_TYPE_SIDE_QUESTION)` + `DeleteCascadeTrajectory` 流程，并过滤临时 `/btw` 会话。
- **OS 与执行引擎解耦（Windows/Linux × IDE/CLI）**：
  - `AgentConfig` 新增 `engine`（`auto | ide | cli`）并将 `platform` 放宽支持 `linux`，`server.py agent` 新增 `--engine` 参数；
  - `IdeEngineProvider`（`WindowsEngineProvider`）支持 Linux `~/.config/Antigravity/app_storage.json`、`/proc/{pid}/exe` 与 `PATH` 自动探测，`CliEngineProvider`（`DeckEngineProvider`）支持 Windows 原生 `agy.exe` 探测；
  - `/internal/health` 与网关 `NodeStatus` 补充 `engine`、`os`、`engine_status`、`engine_message`，支持零开销 CLI 鉴权失败感知（`auth_required` / `missing_binary` / `invalid_binary`）。
- **网关节点热管理与公网隧道适配**：
  - 公网 HTTPS 隧道节点未显式配置探测超时时自动采用 `5.0s`；
  - 新增管理员节点热管理接口 `PUT/DELETE /api/v2/admin/nodes/{node_id}` 与 `GET /api/v2/admin/nodes?include_all=true`，支持原子写回 `gateway_config.json`、并发迭代快照保护、协议白名单及本机 `is_local` 防护。

### Fixed
- **修复「执行过程」折叠卡片展开空白**：`MessageCard` 空消息早退条件补齐 `msg.toolCalls.isEmpty` 与 `msg.thinking.trim().isEmpty` 判断，解决纯工具调用步骤在展开后不可见的问题。
- 修复 `ask_btw` 清理逻辑误调不存在的 `delete_session` 导致临时会话长期残留的问题，并增加 `request-id` 归属校验以消除并发新建会话被误删的竞态。
- 修复 `DeckEngineProvider` 在 Windows 下 `start_new_session` / `os.killpg` / `systemd-run` 的跨平台兼容问题，显式拦截 `.cmd`/`.bat` 包装器，并在 `default_power_executor` 改用真实宿主机 OS 判定电源指令。

---

## [2.4.7] - 2026-12-04

### Added
- **移动端与 Web 端多选上传**：
  - `PlatformBridge.pickFiles` 底层切换至 `FilePicker.pickFiles(...)`，支持手机/平板端与桌面端一次多选多张图片或多份本地文件，Web 端同步放开多图粘贴与多文件拖拽；
  - `HomeScreen` 对多选附件通过 `Future.wait` 并发上传并弹出汇总轻提示，避免连续 Toast 遮挡输入框。

### Fixed
- **Deck 绑定账号实时同步**：
  - `DeckEngineProvider._read_account_email_sync` 改为优先扫描最新 `agy` CLI 日志（`log/cli-*.log` / `cli.log`）中的 `applyAuthResult: email=...` 并脱敏返回，再回退旧 `google_accounts.json`，并在 `fetch_quota(force=True)` 执行 `/quota` 后重新读取，解决切换 Deck 账号后配额刷新但账号显示不更新的问题。
- **Deck 默认目录归属与新建交付物绑定**：
  - 后端过滤 `default-cli-project` / `CLI Project` 伪项目名及节点主目录路径，Deck 选「默认目录 (scratch)」新建对话统一归入通用会话（`general_sessions`），保留真实子目录项目归属；
  - 延长 `DeckEngineProvider.create_session` 探测新建 `brain/<sid>` 的等待上限（最多 10 秒，命中即返）及前端匿名新建绑定轮询（15 次），解决新建默认目录对话错入 `CLI Project` 或停留在假 ID `creating:...` 导致交付物/生成文件不可见的问题。

---

## [2.4.6] - 2026-12-03

### Added
- **Native App 长驻登录态与离线容错**：
  - 网关区分 `flutter-native` 与 Web 会话：Native App 刷新采用 365 天滑动有效期且免轮换（防止弱网重试丢失凭证），Web 端复用检测仅吊销非 Native 会话，不再连坐踢掉手机/平板 App；
  - 前端 `PlatformTokenStore` 持久化 `access_token` 与 `UserProfile` 缓存，`AuthController.restoreSession` 在冷启动遇到网络或网关瞬断时保持已登录状态。
- **Android 平板自由浮窗 / 多窗口适配（联想 ZUI 等）**：
  - `AndroidManifest.xml` 显式声明 `resizeableActivity="true"`、`<layout>` 自由窗口默认/最小尺寸及 `android.supports_size_changes="true"`，移除 `taskAffinity=""` 以兼容 ZUI 自由小窗调度。

### Improved
- **事件流 WebSocket 建连与推送速度优化**：
  - Gateway WS 握手并行化与早期帧保序缓冲；Agent `/agent/ws/events` 支持查询参数免 RTT 预订阅与自适应轮询（`0.1s` 活跃 / `0.4s` 空闲）；
  - 前端预订阅去重、亚秒级退避重连（`500ms` 起步）、Web `online` 事件恢复监听及冷启动并行预连复用。
- **对话切换滚动定位记忆与代码清理**：
  - 按会话记忆上次阅读位置（新进入默认底部，避免跳到中间不明位置）；清理废弃 `new_session_dialog.dart` 与冗余导入。

---

## [2.4.5] - 2026-12-02

### Added
- **右侧工作区「顺便问 (`/btw`)」旁路提问**：
  - 桌面端右侧工作区新增「顺便问」页签（移动端支持弹窗），在主输入框发送 `/btw <问题>` 或直接在旁路面板提问时，不打断主对话、不进发送队列、不写入主会话历史；
  - 后端新增 `POST /agent/sessions/{sid}/btw`（网关通用代理自动透传），自动读取当前会话最近上下文通过临时会话/无状态 CLI 获取简明回答，并在完成后自动清理临时会话，不留历史垃圾记录；
  - 支持连续追问、清空记录以及一键将旁路回答填入主输入框。

---

## [2.4.4] - 2026-12-02

### Added
- **空白窗口新建对话体验（与桌面版一致）**：
  - 点击「+ 新建会话」或项目旁 `+` 不再弹出受限的纯文本弹窗，而是直接切入空白新对话草稿窗口，提供项目/工作区切换与执行模式胶囊，直接使用完整输入坞；
  - 支持在空白新对话中直接插入图片、粘贴截图、拖拽文件并实时预览缩略图，发送首条消息时自动完成会话创建与发送（未发送不产生空会话）。

### Fixed
- **运行中执行过程保持实时展开**：
  - 修正当前仍在运行的回合内中间步骤被提前收起的问题：运行中过程保持实时展开（且过程步骤不乱出时间戳与复制按钮），回合完成后再自动收起为「执行过程」折叠卡片；并加固折叠头部的 `Material` + `InkWell` 点击热区。
- **登录会话稳定性加固（防止等待结果期间意外掉线）**：
  - 前端 `ApiClient.tryRefreshSessionDetailed` 区分明确鉴权失效（`401/403`）与网络超时/断网/`5xx` 瞬时故障，后者不再清空本地凭证或踢回登录页；
  - `HomeScreen` 增加 10 分钟周期及切回前台的静默预刷新保活，网关默认 `access_token_ttl_seconds` 提升至 `7200`（2 小时）。

---

## [2.4.3] - 2026-12-02

### Added
- **中间过程聚合折叠与消息时间戳**：
  - 同回合内最终回答之前的思考、过渡说明与工具调用自动聚合为可折叠的「执行过程」卡片（已完成默认收起，运行中/命中搜索/含审批或提问时自动展开），仅在最终完整回答底部保留耗时、时间戳与复制按钮；
  - 用消息时间戳替代原本明面展示的模型名称，模型信息改为时间戳 Tooltip / 点击轻提示。
- **Discord Webhook 在线热配置与教程**：
  - 网关新增管理员接口 `PUT /api/v2/notifications/config`，支持实时更新与原子写回 `gateway_config.json`；
  - 「设置 → 网络与通知」新增 Discord/ntfy 状态徽章、脱敏预览、URL 与阈值设置、发送测试通知及可折叠的 5 步配置教程；
  - 补齐 `User-Agent` 与 `discordapp.com` 域名规范化，避免触发 Discord/Cloudflare 拦截。
- **配额脱敏账号展示与强制刷新**：
  - 支持展示当前节点已登录账号的脱敏标识（`account_masked`），刷新按钮支持 `?force=true` 绕过缓存实时拉取。

### Fixed
- **配额系列跟随与 Deck 模型切换粘性**：
  - 侧边栏左上角总额度条改为跟随当前选中模型系列动态计算，不再固定只显示 Claude 额度；
  - 修复 Deck CLI 会话切换模型仅下一句生效问题，实现按会话持久化并沿用所选模型。
- **PWA 启动页防卡屏加固**：
  - 自动清理旧版 Service Worker、加入首帧轮询兜底以及加载超时/报错后的一键刷新重试自愈。

---

## [2.4.2] - 2026-11-30

### Fixed
- **修复 Markdown 正文丢字体回退链与排版过松问题**：
  - `MarkdownMessageBody` 改为基于 `baseSheet = MarkdownStyleSheet.fromTheme(theme)` 派生 `p`/`h1`/`h2`/`h3`/`strong`/`em`/`a`/`listBullet`/`blockquote`/`tableHead`/`tableBody`，保留全局 `Inter` + CJK 双字体回退链；
  - 收紧正文字号至 `13.5`、行高至 `1.52`，并设置 `blockSpacing: 8.0` 与 `listIndent: 18.0`，对齐原型紧凑阅读质感；
  - 行内 `code` 与 `CodeBlockWidget` 代码块在 `AgyMono` 回退链末尾追加主题 CJK 字体，确保中英混排代码与行内标签样式一致。

---

## [2.4.1] - 2026-11-30

### Added
- **中/日主语言与英文次语言字体隔离**：
  - `AppFonts` 与 `ThemeState` 拆分为 `cjkFont`（系统默认、霞鹜文楷、思源宋体、BIZ UDP Gothic、Shippori Mincho）与 `latinFont`（默认 `AgyInter`、`AgyMono`、系统无衬线），应用启动挂载节点后自动预加载远端字体，代码块、路径与 Diff 统计固定使用 `AgyMono`（`JetBrains Mono`），设置页拆分为主/次语言双选择器并兼容旧 `app_font_id` 配置。
- **右侧工作区新增「评审」选项卡**：
  - 宽屏工作区升级为三段式切换栏（`文件与预览` / `评审` / `远程终端`），新增 `ChangeReviewSheet(isEmbedded: true)` 嵌入式 Diff 评审模式；桌面端点击输入坞「审查变更」、本轮变更气泡或工具调用 Diff 胶囊直接切入右侧工作区「评审」页签，窄屏保留底部弹窗。
- **Artifacts 交付物智能过滤与摘要展示**：
  - 后端 `list_session_artifacts` 排除 `scratch/`、`browser_sandbox/`、`*.metadata.json`、`.resolved*` 快照、压缩包与 `userFacing: false` 临时产物，并解析同级 `.metadata.json` 中的 `summary` 与 `artifact_type`；
  - 前端 `SessionArtifactsSheet` 新增交付物类型徽章与摘要展示，桌面端点击文本预览自动关闭弹窗并在右工作区展示。

### Changed
- **桌面工作台视觉 1:1 精细校准与移动端顶栏精简**：
  - 侧边栏移除「新建会话」右侧 `N` 角标，将 `AGY Remote` 左侧图标改造为可按需展开的全局搜索按钮，保留节点/配额卡控制按钮与可折叠多模型详细配额；
  - 移动端（`< 900px`）`AppBar.actions` 移除顶栏节点切换按钮释放标题空间（节点切换收敛至侧边抽屉）；
  - 修复 `SessionChangesBar` 嵌入式底栏中「审查变更」按钮未贴右对齐的问题，优化 Markdown 表格细线边框与「回到底部」按钮悬停位置；
  - 新增 `ThemeState.buildCompactTextTheme` 统一归零 Material 3 默认字间距（消除 `bodyLarge`/`bodyMedium`/`bodySmall`/`labelSmall` 额外的 `0.25–0.5` 字距扩张）并对齐 Markdown 正文/代码字距。

---

## [2.4.0] - 2026-11-30

### Changed
- **前端界面与视觉层级完全重构（全新桌面三栏工作台）**：
  - **三层视觉色阶体系**：重构 `AppColors` 及 `web/index.html` 启动过渡色，深色模式采用 **Graphite Ink**（`darkRail #0D1014` / `darkBg #13171D` / `darkSurface #181D25` / `darkCard #1E242E`），浅色模式采用 **Crisp Gallery Stone**（`lightRail #F2F4F7` / `lightBg #FFFFFF` / `lightSurface #F7F9FB`），以细腻材质明度差与高对比边框确立侧栏、主阅读区与浮层卡片的视觉层级；
  - **全高无遮挡三栏桌面工作台**：宽屏（`>= 900px`）取消传统全局 AppBar，左侧会话轨（`280px`）、中央对话流（`780px` 专注阅读列）与右侧工作区从 `y = 0` 全高贯通，顶栏统一 `54px` 高度；移除顶栏与侧栏重复的主题切换和设置入口，收敛为会话标题、所属项目、站内搜索、产物与统一的「工作区」开关，并在滚动后浮现细分隔线；右侧工作区采用分段切换栏（文件预览 / 远程终端）；
  - **侧边栏常驻轨与保留可展开多模型配额**：桌面常驻侧栏新增 `54px` 品牌头与侧栏收起/展开控制，「新建会话」升级为强调色主按钮，选中会话新增左侧强调指示条；底部配额模块完整保留点击展开多模型详细配额（5h / 周额度进度条、重置时间与刷新）；
  - **悬浮聚焦输入坞与移动端零破坏兼容**：重构 `BottomInputBar` 为带聚焦强调边框与轻微桌面阴影的圆角输入坞；`< 900px` 移动端与 PWA 继续保持轻量 AppBar 与抽屉交互。

### Added
- **网关 ntfy 推送通知支持**：
  - `GatewayConfig` 新增 `ntfy_url`、`ntfy_token`（Bearer 鉴权）与 `ntfy_nodes`（按节点过滤推送列表，留空默认推送全部在线节点）；
  - `DiscordNotificationMonitor` 支持 Discord 与 ntfy 双渠道独立或同时启用，通过 ntfy JSON 发布接口发送精简三行状态通知（仅推送状态、标题与节点/耗时，不泄露 AI 回复正文），并按完成（`priority=3`）、审批/`ask_question` 超时（`priority=4`）与异常中断（`priority=5`）分级推送；
  - `/api/v2/notifications/status` 新增 `ntfy_configured`、`ntfy_nodes` 字段，`/api/v2/notifications/test` 同步支持对所有已启用渠道发测试通知。

### Fixed
- **修复 Steam Deck CLI 误报 `error: interrupted` 问题**：
  - `DeckEngineProvider` 增加主动停止进程追踪与异步完成竞争保护，过滤主动打断或新任务已接管时旧进程退出产生的伪 `error: interrupted` 错误卡片，并自动剥离无害的 `--mode auto` 账户提示与兜底绑定延迟创建的会话目录。

---

## [2.3.8] - 2026-11-29

### Added
- **会话原生重命名与永久删除链路**：
  - Node Agent 新增 `POST /agent/sessions/{sid}/rename`，Windows 节点优先调用 `ConversationService/UpdateConversation` 修改标题并兼容写入 `annotations/<sid>.pbtxt`；归档/召回与删除同步支持原生接口及 `purge_disk=true` 本地清理。
- **英日开源字体按需托管**：
  - `AppFonts` 新增 `Inter 英文`（`Inter-Regular.ttf`）、`BIZ UDP 黑体`（`BIZUDPGothic-Regular.ttf`）与 `日文明朝体`（`ShipporiMincho-Regular.ttf`）三款免费商用静态字体，延续零包体按需加载方案并补齐日语回退链。

### Changed
- **会话长按 / 三点完整操作菜单重构**：
  - 移除会话条目右下角易误触的小置顶与归档图标：手机端通过长按唤起大触控区底部菜单，Web/平板端在首行右侧展示单一 `⋮` 更多菜单；
  - 双端统一提供「重命名」「置顶/取消置顶」「复制标题 / 复制会话 ID」「归档」「删除（红色确认永久删除）」完整功能，并按写/删权限精确控制。
- **聊天消息列表正向流式布局与智能滚动**：
  - 新增 `chat_scroll_policy.dart` 并重构聊天主列表为正向流式布局（`reverse: false`）：自己发消息后平滑滚至底部；收到新 AI 回复或流式输出变长时不再强行拽到最底部，而是停留在新消息开头；
  - 向上翻看历史时不打断阅读，右下角提示「有新消息 ↓」点击直达新消息开头；顶部「加载更早消息」与站内搜索同步适配位置锚定。

---

## [2.3.7] - 2026-11-28

### Added
- **Antigravity 原生 Automations 自动化管理**：
  - Node Agent 直接对接 `~/.gemini/config/sidecars/*/sidecar.json`、`~/.gemini/config/config.json` 与 `~/.gemini/antigravity/sidecar_data/*`，提供自动化列表、启停切换、立即运行、历史会话跳转、调度日志查看与新建/编辑/删除接口；
  - 侧边栏「新建会话」正下方新增原生风格「自动化」入口及 `AutomationsPanel` 看板。
- **侧边栏分组切换（按项目 / 按活跃）**：
  - 新增 `SidebarPrefsController` 持久化分组偏好，支持在「按项目」与「按活跃」（运行中 / 已置顶 / 今日 / 近 7 天 / 更早）视图间一键切换。
- **桌面端同步会话归档与召回**：
  - 归档/恢复会话同步写入 `~/.gemini/antigravity/annotations/<sid>.pbtxt` 的 `archived` 状态与时间戳；新增 `GET /agent/sessions/archived` 与 `POST /agent/sessions/{sid}/restore`；
  - 侧边栏会话删除图标统一为归档语义，并在底部新增「已归档」入口与 `ArchivedSessionsDialog`（支持搜索、查看与一键召回）。
- **多格式文件预览增强（HTML / `<agent-embed>` / PDF / Office）**：
  - Web 端新增安全沙箱 `WebEmbedFrame`（`<iframe sandbox="allow-scripts">` + 主题 CSS 变量注入），支持 `.html`/`.htm` 交互预览、源码切换与刷新，非 Web 端提供浏览器打开与源码查看兜底；
  - `MessageCard` 新增 `<agent-embed>` 解析并渲染 `AgentEmbedCard` 交互预览卡片；
  - Web 端支持 PDF 同源内嵌预览；
  - Node Agent 新增纯标准库 Office 解析器（`.docx` / `.xlsx` / `.pptx` → Markdown）及 `GET /agent/files/preview`，前端复用 `FileViewerSheet` 只读渲染表格与正文并保留原文件下载。

### Changed
- **侧边栏底部精简与响应式 5 分类设置页重构**：
  - 将侧边栏底部精简为「已归档」与单行底栏（左侧头像+用户名直达账号设置，右侧主题切换与设置入口），手机窄屏同步隐藏 AppBar 右上角冗余的主题与设置按钮；
  - 抽出独立的响应式 `SettingsView`：宽屏（≥ 720px）为居中分栏弹窗，手机端为全屏两级页（一级分类菜单带实时摘要 → 二级详情页），拆分为「外观与显示」「消息与输入」「节点控制」「连接与通知」「账号与关于」5 大分类，并将原英文 `'Input Box'` 全面中文化。

---

## [2.2.0] - 2026-11-25

### Added
- **任务执行耗时显示与实时正计时**：
  - 新增 `DurationUtils`（`formatTaskDuration` / `formatLiveElapsed` / `computeTurnDurationsByMsgIdx`），基于日志原生 ISO 时间戳精确计算每轮总耗时，在每轮末尾 AI 回复左下角展示 `耗时 1m 24s`；
  - 思考/运行指示器升级为每秒刷新的 `_LiveThinkingIndicator`（`正在思考并执行... · 01:24`）。
- **Discord Webhook 离线通知卡片**：
  - 网关新增 `DiscordNotificationMonitor`（在 `gateway_config.json` 统一配置 `discord_webhook_url`）：当无活跃 WebSocket 客户端订阅该会话且运行满 15 秒完成或异常中断时发送红/绿 Embed 卡片；当出现 `ask_question` 交互且超过 10 秒未响应时强制发送黄色 Embed 提醒；
  - 新增 `GET /api/v2/notifications/status` 与管理员专用 `POST /api/v2/notifications/test`，并在客户端「通用设置」弹窗内展示启用状态与「发送测试通知」入口。
- **快捷指令抽屉（`+` 号菜单）**：
  - 新增 `QuickCommandsController` 与 `QuickCommandsSheet`，保留输入框上方极简空间的同时在 `+` 号菜单提供「快捷指令」入口，预置常用开发协同话术并支持本机自由新增、编辑、删除与恢复默认，点按填入或右侧一键直发。
- **弱网离线发信暂存与重连自动补发**：
  - 新增 `OfflineOutboxStore` 与 `OfflineOutboxBar`：纯文本指令在节点离线或遭遇网络超时/502-504 异常时自动持久化进入本机待发区并在输入框上方展示琥珀色可展开提示条（支持编辑、撤回、手动重试），WebSocket 重连或前台恢复在线时按 FIFO 顺序自动补发（含附件消息保留附件不丢弃）。

### Fixed & Hardened
- **修复 Windows 独立计划任务下新建会话报 `ANTIGRAVITY_LS_ADDRESS is not set` 错误**：
  - `WindowsEngineProvider._discover_hub_sync()` 升级为按 `mtime` 排序并优先校验本地 TCP 端口存活，避免命中历史残留的僵尸 `hub_*.json`；
  - 调用 `language_server.exe agentapi`（新建会话与发消息回退）时自动注入 `ANTIGRAVITY_LS_ADDRESS` 与 `ANTIGRAVITY_CSRF_TOKEN` 环境变量。
- **彻底解决 `ask_question` 移动端提交死锁问题**：
  - 前端 `_AskQuestionCard` 提交交互选项改为专用直发链路（强制 `deliveryMode: 'immediate'` + `interrupt: true`），不再误入运行中会话的待发队列；
  - 后端 `SendMessageRequest` 与 `POST /agent/sessions/{sid}/messages` 新增 `interrupt` 标志：当会话处于运行挂起态时，Windows/Deck 均先干净停止悬空等待中的 `ask_question` 调用，随后立即注入 `[选择回复]` 继续执行。

---

## [2.1.3] - 2026-11-24

### Added
- **项目旁运行状态呼吸灯提示**：
  - `QuotaDrawer` 在折叠/展开的项目标题旁新增动态绿色呼吸灯（`_ProjectBreathingDot`），当该项目内存在运行中的会话时持续呼吸闪烁，存在 2 个及以上运行中会话时同步显示数量角标，无需点开项目即可一眼察觉活跃任务。

### Fixed & Hardened
- **修复长回复被 `<truncated N bytes>` 腰斩截断的问题**：
  - `BaseEngineProvider.get_transcript_path()` 与 `SessionEventHub` 实时监听流改为优先读取无损完整版 `transcript_full.jsonl`（旧会话无该文件时自动回退 `transcript.jsonl`），解决单条 AI 回复超过约 4KB 时因读取紧凑日志而丢失中间段落的问题；
  - `SessionEventHub` 新增监听路径切换时的 `step_index` 无缝衔接与多块回溯行尾偏移计算，并在聊天流工具胶囊解析时限制超长内联文件字符串体积。
- **多节点离线缓存死锁修复与实时状态同步**：
  - `HubController` 新增 `refreshNodes()` 并发去重刷新接口：在 WebSocket 断线重连/意外断开、App 从后台恢复、打开侧边栏、打开顶部节点切换菜单以及 60 秒轮询时自动向网关刷新各节点最新在线状态；
  - `switchNode()` 在遇到本地缓存显示离线或缺失的节点时，先向网关实时重探一次后再判断能否切入，消除远端主机重启上线后必须退出重新登录才能恢复连接的死锁问题；
  - 侧边栏 `目标控制主机` 标题栏新增手动刷新按钮，且点击当前处于断线/离线状态的节点也会触发重探与 WS 重连。
- **全盘代码质量与安全加固**：
  - 在 `AndroidManifest.xml` `<queries>` 中补充 `android.media.action.IMAGE_CAPTURE`，确保 Android 11+ 设备拍照上传 `resolveActivity` 可正常识别系统相机；
  - 服务端沙箱敏感文件黑名单新增 `key.properties`、`*.jks`、`*.keystore`、`*.pfx`、`*.p12` 拦截；
  - 网关登录限流增加 `_resolve_client_ip`，仅对本地回环代理（`127.0.0.1` / `::1`）信任 `CF-Connecting-IP` 与 `X-Forwarded-For`；
  - 修复 `HubController.switchNode` 切换节点时遗漏清理 `sessionQueue` 状态的问题；
  - 统一后端 `__version__`、`pyproject.toml` 与网关/节点 FastAPI 版本号源。

---

## [2.1.2] - 2026-11-24

### Added
- **每轮对话内嵌 Diff + 底部最新修改并存**：
  - 后端 `/agent/sessions/{sid}/changes` 新增 `turns`（按轮次聚合的轻量变更列表）及 `turn_id` 精确筛选参数。
  - 前端在每轮产生文件修改的 AI 回复末尾自动内嵌 `本轮修改` 可展开卡片（对齐桌面端 Antigravity 风格），同时保留底部 `最新修改` 常驻栏与单步工具胶囊跳转；`ChangeReviewSheet` 支持 `单步 #N` / `本轮修改` / `最新修改` / `全部修改` 四档范围自由切换。
- **工作区音视频免预缓存流播与系统相册联动**：
  - `FileUtils` 新增常见视频/音频格式识别与彩色图标区分，`WorkspaceFilePickerDialog` 新增音视频播放入口。
  - Android 原生层（`MainActivity.kt`）新增 `openRemoteMedia` 直接拉起系统视频/音乐播放器流式播放（无需提前下载整个文件）；图片应用内缩放弹窗支持一键拉起系统相册。
- **LaTeX 数学公式转 Unicode 渲染**：
  - 新增 `LatexMathConverter`，在 Markdown 渲染前将行内（`$...$`、`\( ... \)`）与块级（`$$...$$`、`\[ ... \]`）数学公式转译为标准 Unicode 符号与上下标（如 `$\min$` $\rightarrow$ `min`、`$\ge$` $\rightarrow$ `≥`、`$x_1$` $\rightarrow$ `x₁`），自动跳过代码块与货币数字并防止未转译下划线被误解析为斜体。
- **iOS PWA 专属打磨与 SE3 小屏适配**：
  - 生成 `180×180` 24-bit 纯白底 `apple-touch-icon.png` 及全套 iOS 原生 `AppIcon` 图集，修复透明背景在 iOS 主屏幕被染黑的问题。
  - 优化 `web/index.html` 与 `manifest.json`：加入系统明暗双态自适应启动过渡屏、`viewport-fit=cover`、`overscroll-behavior: none`，放开 `orientation: any` 旋转限制，并修复 iOS Safari 异步外链打开被弹窗拦截与 `SessionChangesBar` / 范围切换栏在 `375px` 窄屏下的溢出问题。

### Changed
- **单架构 APK 流水线与版本递增基线**：
  - 简化 `.github/workflows/build-android.yml`，移除多余的 `build_universal` 勾选项并只构建 `android-arm64` 单一 APK。
  - 将 `pubspec.yaml` 版本基线升级至 `5000+`，跨越历史 `--split-per-abi` 的 `2000` 版本号偏移量，确保持续覆盖安装升级不提示降级冲突。

### Fixed & Hardened
- **Windows 映射网络驱动器路径兼容**：修复 `RootRegistry` 在调用 `Path.resolve()` 后将 RaiDrive 等映射盘符（如 `Z:\`）改写为 `\\RaiDrive-Tetra\WebDAV\` 导致客户端路径前缀匹配失败的问题（内部保留真实路径解析与安全校验，对外清单保留客户端原始盘符）。

---

## [2.1.0] - 2026-11-23

### Added
- **Android 原生系统下载器接管**：集成 `DownloadManager` 托管后台下载（支持漫游网络与通知栏进度展示，并修复同步极速失败弹窗卡死与取消令牌）；文件签名票据 TTL 由 60 秒延长至 600 秒。
- **Android 平板与宽屏响应式布局**：新增 `ResponsiveLayout`，在 `>= 900dp` 宽度屏幕启用可折叠常驻左侧栏、`840px` 居中阅读列、`1080px` 工作区抽屉宽度与横屏紧凑输入栏。
- **品牌自适应图标**：绘制并校准了垂直视觉重心的无阴影 Google 四色几何 `A` 图标（适配 Android Adaptive Icon、Web Favicon 与 PWA）。
- **智能初始会话选择与 Diff Scope**：进入节点优先自动打开运行中会话（无则选最近修改活跃会话）；工作区根目录同步时预注册 SQLite 内全部 `workspace_uris`；前端 `file:///` 路径与 `#L...` 行号锚点解析加固。
- **Tier-2 原生能力与极简重构**：支持系统分享接收（Share Target）、系统相机直拍、前台任务运行状态常驻通知与后台完成/`ask_question` 震动提醒、4 款自托管按需字体加载及侧边栏会话置顶独立分组。

---

## [2.0.0] - 2026-11-23

### Added
- **架构重构（Edge Gateway + 无状态 Node Agent）**：废弃 v1.x 单体脚本服务端，全面解耦为独立 Gateway 与多租户受控 Agent；支持 `scrypt` 密码哈希、登录防爆破、HttpOnly Cookie + Bearer 双通道 Token 刷新复用检测、HMAC-SHA256 防重放内网签名。
- **实时与只读边界重构**：引入基于字节偏移量的 Per-Connection `SessionEventHub`、官方 `conversation_summaries.db` 严格只读（`?mode=ro`）、Connect-RPC 与 PGID 真实打断。
- **桌面级工作区协同**：新增会话变更 Diff & Comment 逐段评审、多 Git 仓库 `uncommitted / HEAD` Diff、受控文本轻编辑（带 `mtime` 冲突保护）、持久化每会话消息队列、任务步骤进度栏、工具调用输入输出详情、Artifacts 浏览器与 6 套 Catppuccin / Nord 明暗双模式主题。

---

## [1.3.7] 及早期版本 - 2026-11-22 ~ 2026-11-23

- 完成早期 Windows 守护进程重连、跨节点配额同步、侧边栏折叠配额胶囊卡片（v1.3.5）、会话切换防黑屏修复（v1.3.6）及基础 Flutter Web/Mobile 控制闭环。
